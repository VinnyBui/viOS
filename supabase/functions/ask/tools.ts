// The five tools the model can call. Each is a read-only database function;
// this file says what the model may pass and what it gets back.

import { formatCents } from "./money.ts";

export type Ref =
  | { type: "entry"; id: string; matched_item?: string | null }
  | {
    type: "split";
    id: string;
    group_id: string;
    date: string;
    place: string | null;
    my_share_cents: number;
    bill_total_cents: number;
    matched_item: string | null;
  };

const GROUPS = ["income", "savings", "bills", "expenses", "debt"];

const DATE = { type: "string", description: "YYYY-MM-DD, included in the range." };
const OPEN_DATE = { type: "string", description: 'YYYY-MM-DD, or "" for no bound.' };
const groups = (empty: string) => ({
  type: "array",
  items: { type: "string", enum: GROUPS },
  description: `Budget groups. [] means ${empty}.`,
});
const categories = {
  type: "array",
  items: { type: "string" },
  description: "Category names, as listed in the instructions. [] means any.",
};
const places = {
  type: "array",
  items: { type: "string" },
  description: "Place names or place keys. Spellings are matched. [] means any.",
};
const SPENDING = "spending: expenses, bills and debt, or any group when categories are named";

function tool(name: string, description: string, properties: Record<string, unknown>) {
  return {
    name,
    description,
    strict: true,
    input_schema: {
      type: "object" as const,
      additionalProperties: false,
      required: Object.keys(properties),
      properties,
    },
  };
}

export const TOOLS = [
  tool("spending_total", "The total and number of entries in a date range.", {
    from: DATE,
    to: DATE,
    groups: groups(SPENDING),
    categories,
    places,
  }),
  tool(
    "compare_periods",
    "Totals of two date ranges, with the difference (first minus second) and the percentage.",
    {
      from: DATE,
      to: DATE,
      other_from: DATE,
      other_to: DATE,
      groups: groups(SPENDING),
      categories,
      places,
    },
  ),
  tool("breakdown", "Totals by category, place or month in a date range, largest first (months newest first).", {
    by: { type: "string", enum: ["category", "place", "month"] },
    from: DATE,
    to: DATE,
    groups: groups(SPENDING),
    categories,
    places,
  }),
  tool("list_entries", "Entries with their place, note and receipt items. At most 25, with the full count.", {
    from: OPEN_DATE,
    to: OPEN_DATE,
    groups: groups("any group"),
    categories,
    places,
    sort: { type: "string", enum: ["newest", "oldest", "largest", "smallest"] },
    limit: { type: "integer", description: "1 to 25." },
  }),
  tool(
    "search_log",
    "Finds entries, receipt items and split bills by what they were, when you don't know the exact place or category.",
    {
      query: { type: "string", description: 'A few words for what to find, such as "soup" or "something sweet".' },
      from: OPEN_DATE,
      to: OPEN_DATE,
    },
  ),
];

export class BadToolInput extends Error {}

const isDate = (v: unknown) => typeof v === "string" && /^\d{4}-\d{2}-\d{2}$/.test(v) && !Number.isNaN(Date.parse(v));

function date(v: unknown): string {
  if (!isDate(v)) throw new BadToolInput("Dates are YYYY-MM-DD.");
  return v as string;
}

const openDate = (v: unknown) => v === "" ? null : date(v);

function strings(v: unknown): string[] {
  if (!Array.isArray(v) || v.length > 30 || v.some((x) => typeof x !== "string")) {
    throw new BadToolInput("Expected a short list of names.");
  }
  return (v as string[]).map((x) => x.slice(0, 100));
}

/// The database call for a tool the model asked for. Ranges end at [today]:
/// like Analytics, a total never counts an entry dated ahead.
export function rpcFor(name: string, input: unknown, today: string): { fn: string; args: Record<string, unknown> } {
  const i = (input ?? {}) as Record<string, unknown>;
  const upTo = (v: string) => v > today ? today : v;
  const filters = () => {
    const g = strings(i.groups);
    if (g.some((x) => !GROUPS.includes(x))) throw new BadToolInput("Unknown group.");
    return { p_groups: g, p_categories: strings(i.categories), p_places: strings(i.places) };
  };
  switch (name) {
    case "spending_total":
      return { fn: "ask_spending_total", args: { p_from: date(i.from), p_to: upTo(date(i.to)), ...filters() } };
    case "compare_periods":
      return {
        fn: "ask_compare_periods",
        args: {
          p_from: date(i.from),
          p_to: upTo(date(i.to)),
          p_other_from: date(i.other_from),
          p_other_to: upTo(date(i.other_to)),
          ...filters(),
        },
      };
    case "breakdown":
      if (!["category", "place", "month"].includes(i.by as string)) throw new BadToolInput("Unknown breakdown.");
      return { fn: "ask_breakdown", args: { p_by: i.by, p_from: date(i.from), p_to: upTo(date(i.to)), ...filters() } };
    case "list_entries": {
      const sort = ["newest", "oldest", "largest", "smallest"].includes(i.sort as string) ? i.sort : "newest";
      const limit = Number.isInteger(i.limit) ? Math.min(Math.max(i.limit as number, 1), 25) : 25;
      return {
        fn: "ask_list_entries",
        args: {
          p_from: openDate(i.from),
          p_to: upTo(openDate(i.to) ?? today),
          ...filters(),
          p_sort: sort,
          p_limit: limit,
        },
      };
    }
    case "search_log": {
      if (typeof i.query !== "string" || !i.query.trim()) throw new BadToolInput("Say what to find.");
      return {
        fn: "ask_search_log",
        args: { p_query: i.query.slice(0, 200), p_from: openDate(i.from), p_to: openDate(i.to) },
      };
    }
    default:
      throw new BadToolInput("No such tool.");
  }
}

export type ToolOutcome = {
  /// What the model reads: no ids, money already written out.
  content: string;
  /// Every amount it may quote.
  cents: number[];
  /// What to list under an answer that rests on this result.
  refs: Ref[];
  /// True when those are only close matches.
  weak: boolean;
};

/// Splits a database result into what the model reads and what the app lists.
export function shape(name: string, result: unknown): ToolOutcome {
  const data = (result ?? {}) as Record<string, unknown>;
  let refs: Ref[] = [];
  let weak = false;
  let shown: Record<string, unknown> = data;

  if (name === "search_log") {
    let matches = (data.matches ?? []) as Record<string, unknown>[];
    const strong = matches.filter((m) => m.strength === "strong");
    weak = strong.length === 0 && matches.length > 0;
    // Close matches are only offered when nothing fits well.
    if (strong.length > 0) matches = strong;
    refs = matches.map((m): Ref =>
      m.type === "split"
        ? {
          type: "split",
          id: m.id as string,
          group_id: m.group_id as string,
          date: m.date as string,
          place: (m.place as string | undefined) ?? null,
          my_share_cents: (m.my_share_cents as number | undefined) ?? 0,
          bill_total_cents: (m.bill_total_cents as number | undefined) ?? 0,
          matched_item: (m.matched_item as string | undefined) ?? null,
        }
        : {
          type: "entry",
          id: m.id as string,
          matched_item: (m.matched_item as string | undefined) ?? null,
        }
    );
    shown = {
      matches: matches.map(({ id: _id, group_id: _group, similarity: _s, type, ...m }) => ({
        ...m,
        in_entries: type === "entry",
      })),
    };
  } else if (name === "list_entries") {
    const entries = (data.entries ?? []) as Record<string, unknown>[];
    refs = entries.map((e) => ({ type: "entry", id: e.id as string }));
    shown = { ...data, entries: entries.map(({ id: _id, ...e }) => e) };
  } else {
    const { entry_ids, ...rest } = data;
    refs = ((entry_ids ?? []) as string[]).map((id) => ({ type: "entry", id }));
    shown = rest;
  }

  const cents: number[] = [];
  const written = (value: unknown): unknown => {
    if (Array.isArray(value)) return value.map(written);
    if (value === null || typeof value !== "object") return value;
    return Object.fromEntries(
      Object.entries(value).map(([key, v]) => {
        if (key.endsWith("_cents") && typeof v === "number") {
          cents.push(v);
          return [key.slice(0, -"_cents".length), formatCents(v)];
        }
        return [key, written(v)];
      }),
    );
  };
  // Everything a user typed reaches the model only under this key, which the
  // instructions call data.
  return { content: JSON.stringify({ data: written(shown) }), cents, refs, weak };
}
