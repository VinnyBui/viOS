import { assert, assertEquals } from "jsr:@std/assert@1";

import { parseRequest } from "./input.ts";
import { answer, type Deps, MAX_CALLS, type Reply, type Turn } from "./loop.ts";
import { formatCents, plainText, unverifiedAmounts } from "./money.ts";
import { ranges } from "./prompt.ts";
import { rpcFor, shape, type ToolOutcome, TOOLS } from "./tools.ts";

const usage = { input_tokens: 100, output_tokens: 10 };
const says = (text: string): Reply => ({ content: [{ type: "text", text }], stop_reason: "end_turn", usage });
const calls = (name = "spending_total"): Reply => ({
  content: [{ type: "tool_use", id: crypto.randomUUID(), name, input: {} }],
  stop_reason: "tool_use",
  usage,
});
const total: ToolOutcome = {
  content: "{}",
  cents: [159670],
  refs: [{ type: "entry", id: "e1" }],
  weak: false,
};

function deps(replies: Reply[], outcome: ToolOutcome = total) {
  const sent: Turn[][] = [];
  const d: Deps = {
    create(messages) {
      sent.push(structuredClone(messages));
      return Promise.resolve(replies[Math.min(sent.length - 1, replies.length - 1)]);
    },
    runTool: () => Promise.resolve(outcome),
  };
  return { d, sent };
}

Deno.test("amounts are written the way the app writes them", () => {
  assertEquals(formatCents(159670), "$1,596.70");
  assertEquals(formatCents(-5320), "-$53.20");
  assertEquals(formatCents(5), "$0.05");
});

Deno.test("every amount in an answer must come from a tool", () => {
  const known = new Set([159670, -5320, 3200]);
  assertEquals(unverifiedAmounts("You spent $1,596.70, $53.20 more.", known), []);
  assertEquals(unverifiedAmounts("32 dollars on 6 Dec 2026, 3 entries, up 3.4%.", known), []);
  assertEquals(unverifiedAmounts("About $1,600.", known), ["$1,600"]);
  assertEquals(unverifiedAmounts("The total is $0.", known), ["$0"]);
  assertEquals(unverifiedAmounts("That is 1596.71 in all.", known), ["1596.71"]);
  assertEquals(unverifiedAmounts("Roughly $32k.", known).length, 1);
});

Deno.test("answers are plain text", () => {
  assertEquals(
    plainText("**You** spent [here](https://x.test/?q=1) ![a](https://x.test/p.png) https://x.test/z"),
    "You spent here",
  );
});

Deno.test("an answer lists the entries its tools found", async () => {
  const { d, sent } = deps([calls(), says("You spent $1,596.70.")]);
  const result = await answer(d, "How much?", [{ question: "q", answer: "a" }], "system");
  assert(result.status === "answered");
  assertEquals(result.answer, "You spent $1,596.70.");
  assertEquals(result.refs, [{ type: "entry", id: "e1" }]);
  assertEquals(result.match, "exact");
  assertEquals(result.usage, { calls: 2, inputTokens: 200, outputTokens: 20 });
  assertEquals(sent[1].map((m) => m.role), ["user", "assistant", "user", "assistant", "user"]);
});

Deno.test("a made-up amount gets one retry", async () => {
  const fixed = await answer(deps([calls(), says("$2.00"), says("$1,596.70")]).d, "q", [], "s");
  assert(fixed.status === "answered");
  const stuck = await answer(deps([calls(), says("$2.00"), says("$3.00")]).d, "q", [], "s");
  assert(stuck.status === "unverified");
  assertEquals(stuck.answer, null);
  assertEquals(stuck.refs.length, 1);
  assertEquals(stuck.usage.calls, 3);
  const nothing = await answer(deps([says("$2.00")]).d, "q", [], "s");
  assertEquals(nothing.status, "failed");
});

Deno.test("the loop stops at the call limit and on an unusable reply", async () => {
  const endless = await answer(deps([calls()]).d, "q", [], "s");
  assertEquals(endless.status, "failed");
  assertEquals(endless.usage.calls, MAX_CALLS);
  for (const stop_reason of ["refusal", "max_tokens"]) {
    const cut = await answer(deps([{ ...says("x"), stop_reason }]).d, "q", [], "s");
    assertEquals(cut.status, "failed");
  }
});

Deno.test("the input budget stops before the next call", async () => {
  const heavy = { ...calls(), usage: { input_tokens: 59_999, output_tokens: 1 } };
  const result = await answer(deps([heavy]).d, "q", [], "s");
  assertEquals(result.usage.calls, 1);
});

Deno.test("a failing tool is told to the model, not thrown", async () => {
  const { d, sent } = deps([calls(), says("I couldn't find that.")]);
  d.runTool = () => Promise.reject(new Error("That lookup failed."));
  const result = await answer(d, "q", [], "s");
  assert(result.status === "answered");
  assertEquals(result.match, "none");
  assertEquals((sent[1].at(-1)!.content as { is_error: boolean }[])[0].is_error, true);
});

Deno.test("close matches are marked, and pushed out by good ones", () => {
  const match = (id: string, strength: string) => ({ type: "entry", id, strength, amount_cents: 100 });
  const weak = shape("search_log", { matches: [match("a", "weak")] });
  assertEquals(weak.weak, true);
  const mixed = shape("search_log", { matches: [match("a", "weak"), match("b", "strong")] });
  assertEquals(mixed.weak, false);
  assertEquals(mixed.refs, [{ type: "entry", id: "b", matched_item: null }]);
});

Deno.test("an amount from the question may be repeated", async () => {
  const { d } = deps([calls(), says("Nothing over $100.")]);
  const result = await answer(d, "Anything over $100?", [], "s");
  assertEquals(result.status, "answered");
});

Deno.test("a matched receipt item survives a later lookup of the same entry", async () => {
  const { d } = deps([calls("search_log"), calls("list_entries"), says("Noodle House.")]);
  d.runTool = (name) =>
    Promise.resolve({
      ...total,
      refs: [{ type: "entry", id: "e1", ...(name === "search_log" && { matched_item: "Tonkotsu ramen" }) }],
    });
  const result = await answer(d, "q", [], "s");
  assert(result.status === "answered");
  assertEquals(result.refs, [{ type: "entry", id: "e1", matched_item: "Tonkotsu ramen" }]);
});

Deno.test("the model sees money written out and no ids", () => {
  const out = shape("spending_total", { total_cents: 7750, count: 3, entry_ids: ["x", "y"] });
  assertEquals(JSON.parse(out.content), { data: { total: "$77.50", count: 3 } });
  assertEquals(out.cents, [7750]);
  assertEquals(out.refs.length, 2);
  const split = shape("search_log", {
    matches: [{ type: "split", id: "bill", group_id: "g", strength: "strong", my_share_cents: 3200 }],
  });
  assert(!split.content.includes('bill"') && split.content.includes('"in_entries":false'));
  assertEquals(split.refs[0].type, "split");
});

Deno.test("tool schemas are strict, with every field required", () => {
  for (const t of TOOLS) {
    assertEquals(t.strict, true);
    assertEquals(t.input_schema.additionalProperties, false);
    assertEquals(t.input_schema.required, Object.keys(t.input_schema.properties));
  }
});

Deno.test("tool input is checked, and totals end today", () => {
  const input = { from: "2026-12-01", to: "2026-12-31", groups: [], categories: [], places: [] };
  assertEquals(rpcFor("spending_total", input, "2026-12-15").args.p_to, "2026-12-15");
  let threw = 0;
  for (const bad of [{ ...input, from: "last week" }, { ...input, groups: ["rent"] }]) {
    try {
      rpcFor("spending_total", bad, "2026-12-15");
    } catch {
      threw++;
    }
  }
  assertEquals(threw, 2);
});

Deno.test("last month is compared over the same days, clamped", () => {
  assertEquals(ranges("2026-03-31").sameDaysLastMonth, { from: "2026-02-01", to: "2026-02-28" });
  assertEquals(ranges("2026-01-15").sameDaysLastMonth, { from: "2025-12-01", to: "2025-12-15" });
  assertEquals(ranges("2026-12-15").lastSixMonths.from, "2026-07-01");
});

Deno.test("requests are checked, and today must be about today", () => {
  const now = new Date("2026-12-15T23:30:00Z");
  const ask = { action: "ask", question: " How much? ", today: "2026-12-16" };
  assertEquals(parseRequest(ask, now), {
    action: "ask",
    question: "How much?",
    today: "2026-12-16",
    history: [],
  });
  assertEquals(parseRequest({ ...ask, today: "2026-12-18" }, now), null);
  assertEquals(parseRequest({ ...ask, today: "2026-12-32" }, now), null);
  assertEquals(parseRequest({ ...ask, question: "x".repeat(501) }, now), null);
  const long = Array.from({ length: 7 }, (_, i) => ({ question: `q${i}`, answer: "a" }));
  const parsed = parseRequest({ ...ask, history: long }, now);
  assert(parsed?.action === "ask");
  assertEquals(parsed.history.map((h) => h.question), ["q2", "q3", "q4", "q5", "q6"]);
});
