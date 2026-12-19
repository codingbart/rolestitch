import assert from "node:assert/strict";
import test from "node:test";
import { reserveUsage } from "../src/usage.ts";

test("monthly and daily counters reset in UTC and late releases cannot credit a new period", async () => {
  const last = new Date("2026-12-31T23:59:59Z");
  const next = new Date("2027-01-01T00:00:00Z");
  for (const [mode, limit] of [["match", 5], ["resume", 3], ["review", 3], ["interview", 3]]) {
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

test("the shared Claude cap is independent of accounts and resets at midnight UTC", async () => {
  const { reserveClaudeCall } = await import("../src/usage.ts");
  process.env.CLAUDE_DAILY_REQUEST_LIMIT = "2";
  const now = new Date("2026-12-01T22:00:00Z");
  assert.deepEqual(await Promise.all([1,2,3].map(() => reserveClaudeCall(now))), [true,true,false]);
  assert.equal(await reserveClaudeCall(new Date("2026-12-02T00:00:00Z")), true);
  process.env.CLAUDE_DAILY_REQUEST_LIMIT = "0";
  assert.equal(await reserveClaudeCall(now), false);
  delete process.env.CLAUDE_DAILY_REQUEST_LIMIT;
});
