import { migrate } from "drizzle-orm/postgres-js/migrator";
import test from "node:test";
import assert from "node:assert/strict";
import { fileURLToPath } from "node:url";

const skip = !process.env.TEST_DATABASE_URL;
test.before(async () => {
  if (skip) return;
  const url = new URL(process.env.TEST_DATABASE_URL);
  assert.equal(url.hostname, "127.0.0.1");
  assert.equal(url.pathname, "/rolestitch_test");
  process.env.DATABASE_URL = url.href;
  const { orm } = await import("../src/database.ts");
  await migrate(orm, { migrationsFolder: fileURLToPath(new URL("../drizzle", import.meta.url)), migrationsSchema: "rolestitch" });
});
test.after(async () => {
  if (!skip) await (await import("../src/database.ts")).db?.end();
});

test("database pages preserve successful boards across failures and expire closed jobs", { skip }, async t => {
  const { db, listJobs, lookupJob } = await import("../src/database.ts");
  const { syncJobs } = await import("../src/sync.ts");
  const published = new Date().toISOString();
  let outage = false;
  let closed = false;
  let malformed = false;
  let edited = false;
  t.mock.method(globalThis, "fetch", async url => {
    if (url.includes("smartrecruiters.com")) return Response.json({ content: [], totalFound: 0 });
    if (url.includes("lever.co")) return Response.json([]);
    if (!url.includes("/boxinc/")) return Response.json({ jobs: [] });
    if (outage) return new Response(null, { status: 503 });
    if (malformed) return Response.json({ jobs: [{ id: 1 }] });
    return Response.json({ jobs: closed ? [] : [1, 2, 3].map(id => ({
      id, title: id === 3 ? "Senior Backend Engineer (Hybrid)" : "Frontend Engineer",
      absolute_url: "https://example.org/" + id, content: edited && id === 1 ? "Updated posting" : "Fictional posting",
      location: { name: "Kraków" }, updated_at: "2026-01-01", first_published: id === 3 ? published : null,
    })) });
  });
  const params = new URLSearchParams("region=poland&q=krakow&specialty=Frontend&limit=1");
  await syncJobs();
  const first = await listJobs(params);
  const filtered = await listJobs(new URLSearchParams("level=Senior&mode=Hybrid&days=7&company=Box"));
  assert.equal(filtered.total, 1);
  assert.ok(filtered.jobs[0].firstSeen > 0);
  assert.match(filtered.jobs[0].revision, /^[0-9a-f]{64}$/);
  assert.equal(first.total, 2);
  assert.equal(first.jobs.length, 1);
  assert.equal(first.partial, false);
  assert.equal((await lookupJob(first.jobs[0].id)).description, "Fictional posting");
  const records = () => db`select id, public_id, created_at, updated_at, last_seen_at, is_active
    from rolestitch.jobs where board = 'boxinc' and source = 'greenhouse' order by public_id`;
  const initial = await records();
  assert.match(initial[0].id, /^[0-9a-f-]{36}$/);
  assert.equal(first.jobs[0].id, initial[0].public_id);
  await syncJobs();
  const unchanged = await records();
  assert.equal(unchanged[0].updated_at, initial[0].updated_at);
  assert.ok(unchanged[0].last_seen_at > initial[0].last_seen_at);
  edited = true;
  await syncJobs();
  const updated = await records();
  assert.equal(updated[0].id, initial[0].id);
  assert.equal(updated[0].created_at, initial[0].created_at);
  assert.ok(updated[0].updated_at > initial[0].updated_at);
  assert.equal(updated[1].updated_at, initial[1].updated_at);
  assert.equal((await lookupJob(first.jobs[0].id)).description, "Updated posting");
  assert.equal((await listJobs(new URLSearchParams({ q: "%" }))).total, 0);
  malformed = true;
  await syncJobs();
  assert.deepEqual(await records(), updated);
  malformed = false;
  outage = true;
  await syncJobs();
  params.set("cursor", first.nextCursor);
  const second = await listJobs(params);
  assert.equal(second.total, 2);
  assert.equal(second.partial, true);
  assert.notEqual(first.jobs[0].id, second.jobs[0].id);
  assert.equal(second.nextCursor, null);
  assert.deepEqual(await records(), updated);
  outage = false;
  closed = true;
  await syncJobs();
  assert.equal((await listJobs(params)).total, 0);
  const archived = await records();
  assert.equal(archived[0].is_active, false);
  assert.equal(archived[0].last_seen_at, updated[0].last_seen_at);
  assert.equal((await lookupJob(first.jobs[0].id)).isActive, false);
  closed = false;
  await syncJobs();
  const restored = await records();
  assert.equal(restored[0].id, initial[0].id);
  assert.equal(restored[0].is_active, true);
  assert.equal(restored.length, 3);
});

test("PostgreSQL reserves only two concurrent matches per Free account", { skip }, async t => {
  const { db } = await import("../src/database.ts");
  const { reserveUsage } = await import("../src/usage.ts");
  const owner = crypto.randomUUID();
  t.after(() => db`delete from rolestitch.ai_usage where owner = ${owner}`);
  const requests = await Promise.all(Array.from({ length: 12 }, () => reserveUsage(owner, "match")));
  assert.equal(requests.filter(r => r.allowed).length, 2);
  await requests.find(r => r.allowed).release();
  assert.equal((await reserveUsage(owner, "match")).usage.remaining, 0);
  assert.equal((await reserveUsage(owner, "resume")).usage.remaining, 2);
  assert.equal((await reserveUsage(owner, "match", new Date(requests[0].usage.resetsAt))).usage.remaining, 1);
});

test("profile backups are isolated, reject stale writes and support deletion", { skip }, async t => {
  const { db } = await import("../src/database.ts");
  const { profileRequest } = await import("../src/profile.ts");
  const { Readable } = await import("node:stream");
  const owner = crypto.randomUUID();
  t.after(() => db`delete from rolestitch.profiles where owner = ${owner}`);
  const request = (method, version = null, account = owner) => {
    const input = Readable.from([Buffer.from(JSON.stringify({ version, owner, payload: "e30=" }))]);
    input.method = method;
    input.headers = { "content-type": "application/json" };
    return profileRequest(input, account);
  };
  const created = await request("PUT");
  assert.equal(created.status, 200);
  assert.deepEqual((await request("GET", null, "other")).body, {});
  assert.equal((await request("PUT", null, "other")).status, 400);
  assert.equal((await request("GET")).body.payload, "e30=");
  const changed = await request("PUT", created.body.version);
  assert.equal(changed.status, 200);
  assert.equal((await request("PUT", created.body.version)).status, 409);
  assert.equal((await request("DELETE", created.body.version)).status, 409);
  assert.equal((await request("DELETE", changed.body.version)).status, 200);
  assert.deepEqual((await request("GET")).body, {});
});

test("only signed Clerk deletion events erase the selected account and retries are safe", { skip }, async t => {
  const { db } = await import("../src/database.ts");
  const { deletionEvent } = await import("../src/deletion.ts");
  const { createHmac, randomBytes } = await import("node:crypto");
  const { Readable } = await import("node:stream");
  const owner = crypto.randomUUID();
  const key = randomBytes(32);
  process.env.CLERK_WEBHOOK_SIGNING_SECRET = "whsec_" + key.toString("base64");
  t.after(async () => {
    delete process.env.CLERK_WEBHOOK_SIGNING_SECRET;
    await db`delete from rolestitch.profiles where owner in (${owner}, ${owner+"2"})`;
    await db`delete from rolestitch.ai_usage where owner = ${owner}`;
  });
  await db`insert into rolestitch.profiles(owner,payload) values (${owner},'e30='),(${owner+"2"},'e30=')`;
  await db`insert into rolestitch.ai_usage(owner,operation,resets_at,used) values (${owner},'match',now(),1)`;
  const send = async valid => {
    const body = JSON.stringify({ type: "user.deleted", data: { id: owner, deleted: true } });
    const input = Readable.from([Buffer.from(body)]);
    const time = String(Math.floor(Date.now()/1000));
    const signature = createHmac("sha256", key).update("evt."+time+"."+body).digest("base64");
    input.headers = { "svix-id":"evt", "svix-timestamp":time, "svix-signature":valid ? "v1,"+signature : "v1,invalid" };
    return deletionEvent(input);
  };
  assert.equal(await send(false), 400);
  assert.equal((await db`select owner from rolestitch.profiles where owner = ${owner}`).length, 1);
  assert.equal(await send(true), 200);
  assert.equal(await send(true), 200);
  assert.equal((await db`select owner from rolestitch.profiles where owner = ${owner}`).length, 0);
  assert.equal((await db`select owner from rolestitch.ai_usage where owner = ${owner}`).length, 0);
  assert.equal((await db`select owner from rolestitch.profiles where owner = ${owner+"2"}`).length, 1);
});
