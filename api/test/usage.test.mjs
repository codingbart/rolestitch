import assert from "node:assert/strict";
import test from "node:test";
import { reserveUsage } from "../src/usage.ts";

test("monthly and daily counters reset in UTC and late releases cannot credit a new period", async () => {
  const last = new Date("2026-12-31T23:59:59Z");
  const next = new Date("2027-01-01T00:00:00Z");
  for (const [mode, limit] of [["match", 5], ["resume", 3]]) {
    const reserve = date => reserveUsage("example", mode, date);
    const first = await reserve(last);
    assert.equal(first.usage.resetsAt, next.toISOString());
    for (let i = 1; i < limit; i++) assert.ok((await reserve(last)).allowed);
    assert.equal((await reserve(last)).allowed, false);
    const fresh = await reserve(next);
    assert.equal(fresh.usage.resetsAt, mode === "match" ? "2027-01-02T00:00:00.000Z" : "2027-02-01T00:00:00.000Z");
    await first.release();
    assert.equal((await reserve(next)).usage.remaining, limit - 2);
  }
});
