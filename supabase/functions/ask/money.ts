export function formatCents(cents: number): string {
  const abs = Math.abs(cents);
  const whole = Math.floor(abs / 100).toString().replace(/\B(?=(\d{3})+$)/g, ",");
  return `${cents < 0 ? "-" : ""}$${whole}.${String(abs % 100).padStart(2, "0")}`;
}

// "$1,596.70", "$ 53", "-$5", "1596.70 dollars", "12 USD", and a bare number
// with two decimals, which in an answer about money is an amount.
const AMOUNT =
  /\$\s?-?\s?(\d[\d,]*(?:\.\d+)?)(\s?(?:k|m|thousand|million|grand)\b)?|(\d[\d,]*(?:\.\d+)?)\s?(?:dollars?|bucks|usd)\b|(?<![\d.,])(\d[\d,]*\.\d{2})(?![\d%]|\.\d|\s?%)/gi;

/// Cents written in [text], so an answer can repeat "more than $100".
export function amountsIn(text: string): number[] {
  return [...text.matchAll(AMOUNT)]
    .filter((m) => m[2] === undefined)
    .map((m) => Math.round(Number((m[1] ?? m[3] ?? m[4]).replace(/,/g, "")) * 100));
}

/// The amounts written in [text] that aren't any of [allowed] (cents, sign
/// ignored: "$53.20 less" is a difference of -5320).
export function unverifiedAmounts(text: string, allowed: Set<number>): string[] {
  const known = new Set([...allowed].map(Math.abs));
  const bad: string[] = [];
  for (const m of text.matchAll(AMOUNT)) {
    const digits = (m[1] ?? m[3] ?? m[4]).replace(/,/g, "");
    const cents = Math.round(Number(digits) * 100);
    if (m[2] !== undefined || !known.has(cents)) bad.push(m[0].trim());
  }
  return bad;
}

export function plainText(text: string): string {
  return text
    .replace(/!\[[^\]]*\]\([^)]*\)/g, "")
    .replace(/\[([^\]]*)\]\([^)]*\)/g, "$1")
    .replace(/<?\bhttps?:\/\/[^\s>)]+>?/gi, "")
    .replace(/(\*\*|__|`)/g, "")
    .replace(/^\s{0,3}(#{1,6}\s+|>\s?)/gm, "")
    .replace(/^\s*[*-]\s+/gm, "• ")
    .replace(/[ \t]{2,}/g, " ")
    .replace(/\n{3,}/g, "\n\n")
    .trim();
}
