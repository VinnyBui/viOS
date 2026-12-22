// Needs the ANTHROPIC_API_KEY secret. The database is only reached with the
// caller's own token, so row-level security scopes everything.

import Anthropic from "npm:@anthropic-ai/sdk@1.3.0";
import { createClient, type SupabaseClient } from "npm:@supabase/supabase-js@2";

import { parseRequest } from "./input.ts";
import { answer, MAX_OUTPUT_TOKENS, type Reply } from "./loop.ts";
import { systemPrompt } from "./prompt.ts";
import { rpcFor, shape, TOOLS } from "./tools.ts";

const MODEL = "claude-haiku-5-5";

// Supabase stops an Edge Function at 2 s of CPU, and embedding is nearly all
// CPU. A refresh call stops starting new vectors after REFRESH_MS.
const REFRESH_BATCH = 5;
const REFRESH_MS = 500;

const STRONG = 0.8;
const FLOOR = 0.75;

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

  let embedded = 0;
  let done = 0;
  const started = performance.now();
  try {
    for (const { content, ...row } of rows) {
      const embedding = await embed(content as string);
      const stored = await db.rpc("ask_store_embeddings", { p_rows: [{ ...row, embedding }] });
      if (stored.error) return fail("failed", 500);
      embedded += stored.data as number;
      done++;
      if (performance.now() - started > REFRESH_MS) break;
    }
  } catch {
    console.error("embedding failed");
    return fail("failed", 500);
  }
  return json({ embedded, remaining: done < rows.length || rows.length === REFRESH_BATCH });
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

  const categories = await db.from("categories").select("name, group").limit(100);
  if (categories.error) return fail("failed", 500);

  const begun = await db.rpc("ask_begin");
  if (begun.error) return fail("failed", 500);
  const { id, error } = begun.data as { id?: string; error?: string };
  if (error) return fail(error, error === "access_off" ? 403 : 429);

  const system = systemPrompt(request.today, categories.data as { name: string; group: string }[]);
  const client = new Anthropic({ apiKey, maxRetries: 0 });
  const signal = AbortSignal.timeout(DEADLINE_MS);
  const used = { calls: 0, input: 0, output: 0 };
  const ms = { model: 0, tools: 0 };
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
    console.info("ask timing", status, used.calls, Math.round(ms.model), Math.round(ms.tools));
  };

  try {
    const result = await answer(
      {
        async create(messages) {
          const started = performance.now();
          const message = await client.messages.create({
            model: MODEL,
            max_tokens: MAX_OUTPUT_TOKENS,
            thinking: { type: "adaptive" },
            output_config: { effort: "low" },
            system,
            tools: TOOLS,
            messages: messages as Anthropic.MessageParam[],
          }, { signal });
          ms.model += performance.now() - started;
          used.calls++;
          used.input += message.usage.input_tokens + (message.usage.cache_creation_input_tokens ?? 0) +
            (message.usage.cache_read_input_tokens ?? 0);
          used.output += message.usage.output_tokens;
          return message as unknown as Reply;
        },
        async runTool(name, input) {
          const started = performance.now();
          const call = rpcFor(name, input, request.today);
          if (call.fn === "ask_search_log") {
            const vector = await embed(call.args.p_query as string).catch(() => null);
            Object.assign(call.args, { p_embedding: vector, p_strong: STRONG, p_floor: FLOOR });
          }
          const { data, error } = await db.rpc(call.fn, call.args);
          if (error) {
            console.error("tool failed", call.fn, error.code);
            throw new Error("That lookup failed.");
          }
          ms.tools += performance.now() - started;
          return shape(name, data);
        },
      },
      request.question,
      request.history,
      system,
    );
    await finish(result.status);
    if (result.status === "failed") return fail("failed", 502);
    // Haiku still writes this year now and then, though the prompt says not to.
    const thisYear = new RegExp(`\\b([A-Z][a-z]{2} \\d{1,2}), ${request.today.slice(0, 4)}\\b`, "g");
    const text = result.answer?.replace(thisYear, "$1") ?? result.answer;
    return json({ answer: text, match: result.match, entries: result.refs });
  } catch (e) {
    await finish("failed");
    console.error("anthropic error", e instanceof Anthropic.APIError ? e.status : "network");
    if (e instanceof Anthropic.AuthenticationError) return fail("key_rejected", 503);
    if (e instanceof Anthropic.RateLimitError) return fail("busy", 429);
    return fail("failed", 502);
  }
});
