// Answers a question about the caller's own entries with Claude, which gets
// exact figures from read-only database functions. Called by the app's
// Analytics page. {action: "refresh"} instead keeps search vectors up to date.
//
// Needs the ANTHROPIC_API_KEY secret. JWT verification stays on, and the
// database is only ever reached with the caller's own token, so row-level
// security scopes everything. No service role key.

import Anthropic from "npm:@anthropic-ai/sdk@1.3.0";
import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2";

import { parseRequest } from "./input.ts";
import { answer, MAX_OUTPUT_TOKENS, type Reply } from "./loop.ts";
import { systemPrompt } from "./prompt.ts";
import { rpcFor, shape, TOOLS } from "./tools.ts";

const MODEL = "claude-haiku-5-5";

// Vectors embedded per refresh call. An Edge Function worker gets 2 s of CPU;
// lower this if refresh is cut off.
const REFRESH_BATCH = 20;

// Search cut-offs, tuned on the evaluation set.
const STRONG = 0.8;
const FLOOR = 0.75;

// The whole question, so the app never waits on a stuck one.
const DEADLINE_MS = 50_000;

declare const Supabase: {
  ai: {
    Session: new (model: string) => {
      run(text: string, options: { mean_pool: boolean; normalize: boolean }): Promise<unknown>;
    };
  };
};

let session: InstanceType<typeof Supabase.ai.Session> | undefined;

async function embed(text: string): Promise<string> {
  session ??= new Supabase.ai.Session("gte-small");
  const vector = await session.run(text, { mean_pool: true, normalize: true });
  return JSON.stringify(Array.from(vector as ArrayLike<number>));
}

function json(body: unknown, status = 200): Response {
  return new Response(JSON.stringify(body), {
    status,
    headers: { "Content-Type": "application/json" },
  });
}

const fail = (error: string, status: number) => json({ error }, status);

async function refresh(db: SupabaseClient): Promise<Response> {
  const access = await db.from("ask_access").select("enabled").maybeSingle();
  if (access.error) return fail("failed", 500);
  if (access.data?.enabled !== true) return fail("access_off", 403);

  const stale = await db.rpc("ask_stale_sources", { p_limit: REFRESH_BATCH });
  if (stale.error) return fail("failed", 500);
  const rows = stale.data as Record<string, unknown>[];
  if (rows.length === 0) return json({ embedded: 0, remaining: false });

  const embedded = [];
  try {
    for (const { content, ...row } of rows) {
      embedded.push({ ...row, embedding: await embed(content as string) });
    }
  } catch {
    console.error("embedding failed");
    return fail("failed", 500);
  }
  const stored = await db.rpc("ask_store_embeddings", { p_rows: embedded });
  if (stored.error) return fail("failed", 500);
  return json({ embedded: stored.data, remaining: rows.length === REFRESH_BATCH });
}

Deno.serve(async (req) => {
  if (req.method !== "POST") return fail("method", 405);

  const token = req.headers.get("Authorization");
  if (!token) return fail("unauthorized", 401);
  const url = Deno.env.get("SUPABASE_URL");
  const publishable = Deno.env.get("SUPABASE_ANON_KEY");
  if (!url || !publishable) return fail("not_configured", 503);

  let body: unknown;
  try {
    body = await req.json();
  } catch {
    return fail("bad_request", 400);
  }
  // Only for the evaluation set, whose fixture has its own "today". Never set
  // this secret on the live project.
  const pinned = Deno.env.get("ASK_EVAL_TODAY");
  const request = parseRequest(body, pinned ? new Date(`${pinned}T12:00:00Z`) : new Date());
  if (!request) return fail("bad_request", 400);

  const db = createClient(url, publishable, {
    global: { headers: { Authorization: token } },
    auth: { persistSession: false, autoRefreshToken: false },
  });
  if (request.action === "refresh") return await refresh(db);

  const apiKey = Deno.env.get("ANTHROPIC_API_KEY");
  if (!apiKey) return fail("not_configured", 503);

  // Read before ask_begin, so a failure here doesn't use up a question.
  const categories = await db.from("categories").select("name, group").limit(100);
  if (categories.error) return fail("failed", 500);

  const begun = await db.rpc("ask_begin");
  if (begun.error) return fail("failed", 500);
  const { id, error } = begun.data as { id?: string; error?: string };
  if (error) return fail(error, error === "access_off" ? 403 : 429);

  const system = systemPrompt(request.today, categories.data as { name: string; group: string }[]);
  // No retries, so a failure can't multiply calls.
  const client = new Anthropic({ apiKey, maxRetries: 0 });
  const signal = AbortSignal.timeout(DEADLINE_MS);
  // Kept outside the loop, so a question that dies halfway still records what
  // it used.
  const used = { calls: 0, input: 0, output: 0 };
  const finish = async (status: string) => {
    const saved = await db.rpc("ask_finish", {
      p_id: id,
      p_status: status,
      p_model: MODEL,
      p_model_calls: used.calls,
      p_input_tokens: used.input,
      p_output_tokens: used.output,
    });
    if (saved.error) console.error("usage not saved");
  };

  try {
    const result = await answer(
      {
        async create(messages) {
          const message = await client.messages.create({
            model: MODEL,
            max_tokens: MAX_OUTPUT_TOKENS,
            thinking: { type: "adaptive" },
            output_config: { effort: "low" },
            system,
            tools: TOOLS,
            messages: messages as Anthropic.MessageParam[],
          }, { signal });
          used.calls++;
          used.input += message.usage.input_tokens + (message.usage.cache_creation_input_tokens ?? 0) +
            (message.usage.cache_read_input_tokens ?? 0);
          used.output += message.usage.output_tokens;
          return message as unknown as Reply;
        },
        async runTool(name, input) {
          const call = rpcFor(name, input, request.today);
          if (call.fn === "ask_search_log") {
            // Without a vector, search still matches by keyword.
            const vector = await embed(call.args.p_query as string).catch(() => null);
            Object.assign(call.args, { p_embedding: vector, p_strong: STRONG, p_floor: FLOOR });
          }
          const { data, error } = await db.rpc(call.fn, call.args);
          if (error) {
            console.error("tool failed", call.fn, error.code);
            throw new Error("That lookup failed.");
          }
          return shape(name, data);
        },
      },
      request.question,
      request.history,
      system,
    );
    await finish(result.status);
    if (result.status === "failed") return fail("failed", 502);
    return json({ answer: result.answer, match: result.match, entries: result.refs });
  } catch (e) {
    await finish("failed");
    // Log the status only; the app gets a code, never the provider's text.
    console.error("anthropic error", e instanceof Anthropic.APIError ? e.status : "network");
    if (e instanceof Anthropic.AuthenticationError) return fail("key_rejected", 503);
    if (e instanceof Anthropic.RateLimitError) return fail("busy", 429);
    return fail("failed", 502);
  }
});
