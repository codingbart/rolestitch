import { db } from "./database.ts";

export type Operation = "match" | "resume" | "import" | "interview" | "review";
const local = new Map<string, { resetsAt: number; used: number }>();

// Reserve before inference so concurrent workers cannot spend the same final slot.
export async function reserveUsage(owner: string, operation: Operation, now = new Date(), pro = false) {
  const match = operation === "match";
  const limit = match ? (pro ? 50 : 5) : (pro ? 30 : 3);
  return reserve(owner, operation, limit, match, now);
}

// Count attempts because even an incomplete response can incur provider charges.
export async function reserveClaudeCall(now = new Date()) {
  const limit = Number(process.env.CLAUDE_DAILY_REQUEST_LIMIT ?? "25");
  if (!Number.isSafeInteger(limit) || limit < 1 || limit > 2147483647) return false;
  return (await reserve("system:claude", "provider", limit, true, now)).allowed;
}

async function reserve(owner: string, operation: string, limit: number, match: boolean, now: Date) {
  const resetsAt = Date.UTC(now.getUTCFullYear(), now.getUTCMonth() + (match ? 0 : 1),
    match ? now.getUTCDate() + 1 : 1);
  const reset = new Date(resetsAt).toISOString();
  const key = JSON.stringify([owner, operation]);
  let used: number | undefined;
  if (db) {
    const [row] = await db<{ used: number }[]>`
      insert into rolestitch.ai_usage as current_usage (owner, operation, resets_at, used)
      values (${owner}, ${operation}, ${reset}, 1)
      on conflict (owner, operation) do update set
        used = case when current_usage.resets_at < excluded.resets_at then 1 else current_usage.used + 1 end,
        resets_at = excluded.resets_at
      where current_usage.resets_at < excluded.resets_at
         or (current_usage.resets_at = excluded.resets_at and current_usage.used < ${limit})
      returning used`;
    used = row?.used;
  } else {
    if (process.env.NODE_ENV === "production") throw new Error("Usage database required");
    const previous = local.get(key);
    const count = previous?.resetsAt === resetsAt ? previous.used : 0;
    if (count < limit) {
      used = count + 1;
      local.set(key, { resetsAt, used });
    }
  }

  const usage = { limit, remaining: limit - (used ?? limit), resetsAt: reset };
  if (!used) return { allowed: false as const, usage };
  let released = false;
  return { allowed: true as const, usage, async release() {
    if (released) return;
    released = true;
    if (db) {
      await db`update rolestitch.ai_usage set used = used - 1
        where owner = ${owner} and operation = ${operation} and resets_at = ${reset} and used > 0`;
    } else {
      const current = local.get(key);
      if (current?.resetsAt === resetsAt) current.used--;
    }
  } };
}
