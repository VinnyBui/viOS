// The receipt math, apart from the request handling so it can be tested
// without a server. Everything is whole cents.

export const MAX_CENTS = 9_999_999;

export type Kind = "item" | "item_discount" | "bill_discount";
const KINDS = new Set<string>(["item", "item_discount", "bill_discount"]);

/// A line that names a discount rather than something bought. Whole words,
/// so "Coffee" isn't "off" and "Compote" isn't "comp".
const DISCOUNT_LINE =
  /\b(discount|disc|promo|promotion|coupon|savings?|comp|comped|void|voided|off)\b/i;

/// An amount as printed, in cents. Brackets or a minus on either side mean
/// it's taken off: (8.52), -8.52, $-8.52, 8.52-.
export function parseAmount(printed: string): { cents: number; negative: boolean } | null {
  let t = printed.replace(/\s/g, "");
  // 8,52 is a decimal comma; 1,234.50 groups thousands.
  t = /^\D*\d+,\d{2}\D*$/.test(t) ? t.replace(",", ".") : t.replaceAll(",", "");
  const m = /(\d+)(?:\.(\d{1,2}))?/.exec(t);
  if (!m) return null;
  const cents = Number(m[1]) * 100 + Number((m[2] ?? "0").padEnd(2, "0"));
  if (!Number.isSafeInteger(cents) || cents > MAX_CENTS) return null;
  const before = t.slice(0, m.index), after = t.slice(m.index + m[0].length);
  return { cents, negative: /[-−(]/.test(before) || /[-−)]/.test(after) };
}

export interface Item {
  name: string;
  gross: number;
  off: number;
}

export interface Bill {
  items: Item[];
  /// Taken off the whole order, not one item.
  billOff: number;
}

/// An item's name as it's shown: codes and extra spaces gone, and a name
/// printed in capitals put in sentence case. Names with any lower case
/// keep their letters, so "BLT" and "McFlurry" survive. Always the same
/// result for the same text, whichever read it came from.
export function tidyName(printed: string, qty = 1): string {
  let t = printed.replace(/\s+/g, " ").trim().replace(/^#?\d{3,}\s+/, "");
  if (t === t.toUpperCase()) t = t.toLowerCase();
  t = t.charAt(0).toUpperCase() + t.slice(1);
  return qty > 1 ? `${t} ×${qty}` : t;
}

/// The model's lines as items with what came off each. A discount belongs
/// to the item above it; one with nothing above it is on the whole bill.
/// A line counts as a discount when the model says so, when it's printed
/// negative, or when it's named like one, so one wrong label isn't enough
/// to count it as something bought. An extra is decided here, not by the
/// model: a line indented under an item, or starting with a plus, belongs
/// to the item above it.
export function readLines(raw: unknown): Bill {
  const items: Item[] = [];
  let billOff = 0;
  for (const l of Array.isArray(raw) ? raw : []) {
    if (typeof l !== "object" || l === null) continue;
    const text = typeof l.text === "string" ? l.text.trim().slice(0, 80) : "";
    const qty = Number.isInteger(l.qty) && l.qty > 1 && l.qty < 100 ? l.qty : 1;
    const extra = l.indented === true || l.mark === "+";
    const amount = typeof l.amount_text === "string" ? parseAmount(l.amount_text) : null;
    if (amount === null) continue;
    const kind: Kind = KINDS.has(l.kind) ? l.kind : "item";
    const last = items.at(-1);
    if (kind === "bill_discount") {
      billOff += amount.cents;
    } else if (kind === "item_discount" || amount.negative || DISCOUNT_LINE.test(text)) {
      if (last) last.off += amount.cents;
      else billOff += amount.cents;
    } else if (extra && last) {
      last.gross += amount.cents;
    } else if (text.length > 0) {
      items.push({ name: tidyName(text, qty), gross: amount.cents, off: 0 });
    }
  }
  return { items: items.slice(0, 200), billOff };
}

/// How far the lines are from the printed total: positive when they come
/// to more. 0 when there's no total to check against.
export function gap(bill: Bill, tax: number, tip: number, total: number | null): number {
  if (total === null) return 0;
  const items = bill.items.reduce((a, i) => a + i.gross - i.off, 0);
  return items - bill.billOff + tax + tip - total;
}

/// How far the items are from the printed subtotal: positive when they
/// come to more. Stores print the subtotal before or after a whole-bill
/// discount, so the closer of the two counts. 0 when none is printed.
export function subtotalGap(bill: Bill, subtotal: number | null): number {
  if (subtotal === null) return 0;
  const items = bill.items.reduce((a, i) => a + i.gross - i.off, 0);
  const before = items - subtotal, after = items - bill.billOff - subtotal;
  return Math.abs(before) <= Math.abs(after) ? before : after;
}

/// A discount printed as a plain amount and read as an item puts the lines
/// over the total by twice its price. When exactly one item fits that, it
/// was the discount: it comes off the item above it instead.
export function reconcile(bill: Bill, tax: number, tip: number, total: number | null): Bill {
  const over = gap(bill, tax, tip, total);
  if (over <= 0 || over % 2 !== 0) return bill;
  const fits = bill.items.flatMap((i, k) => (i.gross === over / 2 && i.off === 0 ? [k] : []));
  if (fits.length !== 1) return bill;
  const k = fits[0];
  const items = bill.items.map((i) => ({ ...i }));
  const [flipped] = items.splice(k, 1);
  if (k > 0) {
    items[k - 1].off += flipped.gross;
    return { items, billOff: bill.billOff };
  }
  return { items, billOff: bill.billOff + flipped.gross };
}

/// What the app gets: each item at its price after its own discounts, and
/// the bill's discount kept apart so it can be seen and changed.
export function finish(bill: Bill) {
  const items = bill.items
    .filter((i) => i.gross <= MAX_CENTS)
    .map((i) => ({ name: i.name, gross: i.gross, off: Math.min(i.off, i.gross) }));
  const subtotal = items.reduce((a, i) => a + i.gross - i.off, 0);
  return {
    items: items.map((i) => ({ name: i.name, price_cents: i.gross - i.off })),
    discount_cents: items.reduce((a, i) => a + i.off, 0),
    bill_discount_cents: Math.min(bill.billOff, subtotal),
  };
}
