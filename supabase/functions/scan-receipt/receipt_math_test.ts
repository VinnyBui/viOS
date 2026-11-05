// Runs under `deno test` or `node --experimental-strip-types --test`.
import { test } from "node:test";
import assert from "node:assert/strict";

import { finish, gap, parseAmount, readLines, reconcile, subtotalGap, tidyName } from "./receipt_math.ts";

const item = (text: string, amount_text: string, kind = "item") => ({ text, amount_text, kind });

test("amounts read with their sign however it's printed", () => {
  assert.deepEqual(parseAmount("12.50"), { cents: 1250, negative: false });
  assert.deepEqual(parseAmount("(8.52)"), { cents: 852, negative: true });
  assert.deepEqual(parseAmount("8.52-"), { cents: 852, negative: true });
  assert.deepEqual(parseAmount("-$3.00"), { cents: 300, negative: true });
  assert.deepEqual(parseAmount("$-3"), { cents: 300, negative: true });
  assert.deepEqual(parseAmount("$1,234.50"), { cents: 123450, negative: false });
  assert.deepEqual(parseAmount("8,52"), { cents: 852, negative: false });
  assert.deepEqual(parseAmount("4.5"), { cents: 450, negative: false });
  assert.deepEqual(parseAmount("7.99 A"), { cents: 799, negative: false });
  assert.equal(parseAmount("free"), null);
});

test("a bracketed discount comes off the item above, even labelled an item", () => {
  const bill = readLines([item("Salmon roll", "42.60"), item("20%w/ CM", "(8.52)")]);
  assert.deepEqual(finish(bill).items, [{ name: "Salmon roll", price_cents: 3408 }]);
  assert.equal(finish(bill).discount_cents, 852);
});

test("a discount labelled as one counts even printed positive", () => {
  const bill = readLines([item("Burger", "15.00"), item("Member price", "3.00", "item_discount")]);
  assert.deepEqual(finish(bill).items, [{ name: "Burger", price_cents: 1200 }]);
});

test("an indented line joins the item above, whatever the model labelled it", () => {
  const bill = readLines([item("Burger", "15.00"), { ...item("Extra cheese", "1.50"), indented: true }]);
  assert.deepEqual(finish(bill).items, [{ name: "Burger", price_cents: 1650 }]);
});

test("a line starting with a plus joins the item above", () => {
  const bill = readLines([item("Burger", "15.00"), { ...item("Add bacon", "2.00"), mark: "+" }]);
  assert.deepEqual(finish(bill).items, [{ name: "Burger", price_cents: 1700 }]);
});

test("an indented line with nothing above it is an item", () => {
  const bill = readLines([{ ...item("Fries", "4.00"), indented: true }]);
  assert.deepEqual(finish(bill).items, [{ name: "Fries", price_cents: 400 }]);
});

test("names come out the same however the model cased them", () => {
  assert.equal(tidyName("ICED TEA", 2), "Iced tea ×2");
  assert.equal(tidyName("  Iced   tea "), "Iced tea");
  assert.equal(tidyName("00123 LATTE"), "Latte");
  assert.equal(tidyName("BLT sandwich"), "BLT sandwich");
  assert.equal(tidyName("iced tea"), "Iced tea");
});

test("a quantity is shown on the name", () => {
  const bill = readLines([{ ...item("ICED TEA", "6.00"), qty: 2 }]);
  assert.deepEqual(finish(bill).items, [{ name: "Iced tea ×2", price_cents: 600 }]);
});

test("a coupon on the whole bill stays apart from the items", () => {
  const bill = readLines([
    item("Pasta", "20.00"),
    item("Salad", "10.00"),
    item("10% off order", "3.00", "bill_discount"),
  ]);
  const out = finish(bill);
  assert.deepEqual(out.items.map((i) => i.price_cents), [2000, 1000]);
  assert.equal(out.bill_discount_cents, 300);
  assert.equal(out.discount_cents, 0);
});

test("a comped item comes to nothing", () => {
  const bill = readLines([item("Dessert", "9.00"), item("Comp", "9.00", "item_discount")]);
  assert.deepEqual(finish(bill).items, [{ name: "Dessert", price_cents: 0 }]);
});

test("a discount read as an item is found by the printed total", () => {
  // 42.60 + 8.52 read as two items; the receipt's total says 34.08 + 2.73 tax.
  const bill = readLines([item("Salmon roll", "42.60"), item("Cm member", "8.52")]);
  assert.equal(gap(bill, 273, 0, 3681), 1704);
  const fixed = reconcile(bill, 273, 0, 3681);
  assert.equal(gap(fixed, 273, 0, 3681), 0);
  assert.deepEqual(finish(fixed).items, [{ name: "Salmon roll", price_cents: 3408 }]);
});

test("a missed line shows against the printed subtotal even when the total still fits", () => {
  const bill = readLines([item("Burger", "12.00"), item("Iced tea", "3.00")]);
  // The fries were missed and tax read high, so the total still matches...
  assert.equal(gap(bill, 550, 300, 2350), 0);
  // ...but the items are 4.00 short of the printed subtotal.
  assert.equal(subtotalGap(bill, 1900), -400);
  assert.equal(subtotalGap(bill, 1500), 0);
  assert.equal(subtotalGap(bill, null), 0);
});

test("a subtotal printed after a whole-bill discount still fits", () => {
  const bill = readLines([
    item("Pasta", "20.00"),
    item("Salad", "10.00"),
    item("10% off order", "3.00", "bill_discount"),
  ]);
  assert.equal(subtotalGap(bill, 3000), 0);
  assert.equal(subtotalGap(bill, 2700), 0);
  assert.equal(subtotalGap(bill, 2800), -100);
});

test("totals that can't be explained are left as read", () => {
  const bill = readLines([item("Tea", "4.00"), item("Toast", "4.00")]);
  // Over by 8.00: either item could be it, so neither is touched.
  assert.equal(reconcile(bill, 0, 0, 0).items.length, 2);
  // Under the total: nothing to flip.
  assert.equal(reconcile(bill, 0, 0, 1000).items.length, 2);
  // No total printed: nothing to check.
  assert.equal(gap(bill, 0, 0, null), 0);
});

test("discounts can't come to more than what they're taken off", () => {
  const bill = readLines([item("Tea", "4.00"), item("Promo", "(9.00)"), item("Coupon", "50.00", "bill_discount")]);
  const out = finish(bill);
  assert.deepEqual(out.items, [{ name: "Tea", price_cents: 0 }]);
  assert.equal(out.bill_discount_cents, 0);
});
