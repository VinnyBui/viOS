// The model and tools loop, its limits, and the check on the answer. The
// model call and the tool call are passed in, so this runs in tests without
// either.

import type { Exchange } from "./input.ts";
import { plainText, unverifiedAmounts } from "./money.ts";
import { type Ref, type ToolOutcome, TOOLS } from "./tools.ts";

export const MAX_CALLS = 5;
export const MAX_OUTPUT_TOKENS = 2000;
export const MAX_INPUT_TOKENS = 60_000;
export const MAX_REFS = 200;

export type Block =
  | { type: "text"; text: string }
  | { type: "tool_use"; id: string; name: string; input: unknown }
  | { type: string };

export type Reply = {
  content: Block[];
  stop_reason: string | null;
  usage: {
    input_tokens: number;
    output_tokens: number;
    cache_creation_input_tokens?: number | null;
    cache_read_input_tokens?: number | null;
  };
};

export type Turn = { role: "user" | "assistant"; content: unknown };

export type Deps = {
  create(messages: Turn[]): Promise<Reply>;
  /// Throws with a message safe to hand back to the model.
  runTool(name: string, input: unknown): Promise<ToolOutcome>;
};

export type Usage = { calls: number; inputTokens: number; outputTokens: number };

export type Result =
  | {
    status: "answered" | "unverified";
    /// Null when the amounts couldn't be checked: the entries show alone.
    answer: string | null;
    match: "exact" | "closest" | "none";
    refs: Ref[];
    usage: Usage;
  }
  | { status: "failed"; usage: Usage };

export async function answer(
  deps: Deps,
  question: string,
  history: Exchange[],
  system: string,
): Promise<Result> {
  const messages: Turn[] = [
    ...history.flatMap((h): Turn[] => [
      { role: "user", content: h.question },
      { role: "assistant", content: h.answer },
    ]),
    { role: "user", content: question },
  ];
  const usage: Usage = { calls: 0, inputTokens: 0, outputTokens: 0 };
  const allowed = new Set<number>();
  // What the latest round of tools found, which is what the answer rests on.
  let found: ToolOutcome[] = [];
  let retried = false;
  const items = new Map<string, string>();

  const fixedSize = system.length + JSON.stringify(TOOLS).length;
  while (usage.calls < MAX_CALLS) {
    // A rough count of what the next call would send, to stop before the
    // budget rather than after it.
    const next = Math.ceil((fixedSize + JSON.stringify(messages).length) / 4);
    if (usage.inputTokens + next > MAX_INPUT_TOKENS) break;

    const reply = await deps.create(messages);
    usage.calls++;
    usage.inputTokens += reply.usage.input_tokens +
      (reply.usage.cache_creation_input_tokens ?? 0) +
      (reply.usage.cache_read_input_tokens ?? 0);
    usage.outputTokens += reply.usage.output_tokens;

    if (reply.stop_reason === "tool_use") {
      const calls = reply.content.filter((b): b is Extract<Block, { type: "tool_use" }> => b.type === "tool_use");
      const round: ToolOutcome[] = [];
      const results = await Promise.all(calls.map(async (call) => {
        try {
          const outcome = await deps.runTool(call.name, call.input);
          round.push(outcome);
          return { type: "tool_result", tool_use_id: call.id, content: outcome.content };
        } catch (e) {
          return {
            type: "tool_result",
            tool_use_id: call.id,
            content: e instanceof Error ? e.message : "That didn't work.",
            is_error: true,
          };
        }
      }));
      for (const o of round) o.cents.forEach((c) => allowed.add(c));
      for (const r of round.flatMap((o) => o.refs)) if (r.matched_item) items.set(r.id, r.matched_item);
      if (round.some((o) => o.refs.length > 0)) found = round;
      // The reply goes back whole: thinking blocks must stay as they were.
      messages.push({ role: "assistant", content: reply.content }, { role: "user", content: results });
      continue;
    }
    if (reply.stop_reason !== "end_turn") break;

    const text = plainText(
      reply.content.map((b) => b.type === "text" ? (b as { text: string }).text : "").join(""),
    );
    if (!text) break;
    const bad = unverifiedAmounts(text, allowed);
    if (bad.length === 0) return { status: "answered", answer: text, ...listed(found, items), usage };
    if (retried || usage.calls >= MAX_CALLS) return unverified(found, items, usage);
    retried = true;
    messages.push({ role: "assistant", content: reply.content }, {
      role: "user",
      content: `Automatic check: ${bad.join(", ")} is not an amount any tool returned. Answer the question again, ` +
        "using only amounts copied exactly from tool results. Call a tool if you need another figure.",
    });
  }
  // Out of calls or budget, or a reply that can't be used.
  return retried ? unverified(found, items, usage) : { status: "failed", usage };
}

function unverified(found: ToolOutcome[], items: Map<string, string>, usage: Usage): Result {
  const list = listed(found, items);
  return list.refs.length === 0 ? { status: "failed", usage } : { status: "unverified", answer: null, ...list, usage };
}

/// Entries come only from tool results. Good matches push close ones out.
function listed(found: ToolOutcome[], items: Map<string, string>): { match: "exact" | "closest" | "none"; refs: Ref[] } {
  const good = found.filter((o) => !o.weak && o.refs.length > 0);
  const use = good.length > 0 ? good : found;
  const unique = new Map(use.flatMap((o) => o.refs).map((r) => [`${r.type}:${r.id}`, r]));
  const refs = [...unique.values()].slice(0, MAX_REFS).map((r) =>
    items.has(r.id) ? { ...r, matched_item: items.get(r.id) as string } : r
  );
  return { match: refs.length === 0 ? "none" : good.length > 0 ? "exact" : "closest", refs };
}
