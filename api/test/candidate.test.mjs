import test from "node:test";
import assert from "node:assert/strict";
import { polishBoards, smartDescription } from "../src/poland.ts";
import { reserveUsage } from "../src/usage.ts";
import { accountToken, hasPro } from "../src/subscriptions.ts";
import { validateResume } from "../src/importResume.ts";

test("Polish boards paginate and only return public jobs", async t => {
  const listing = { id: "123", name: "Programista", visibility: "PUBLIC", company: { name: "Example" },
    location: { fullLocation: "Kraków", country: "pl" }, releasedDate: "2026-01-01" };
  t.mock.method(globalThis, "fetch", async url => {
    if (url.endsWith("/123")) return Response.json({ jobAd: { sections: { qualifications: { text: "<p>Swift</p>" } } } });
    const row = url.endsWith("offset=0") ? listing : { ...listing, id: "999", visibility: "PRIVATE" };
    return Response.json({ content: [row], totalFound: 2 });
  });
  const result = await polishBoards[0].load();
  assert.equal(result.jobs.length, 1);
  assert.equal((await smartDescription(result.jobs[0].id)).description, "Swift");
});

test("subscriptions require Apple verification and allowances stay separate", async () => {
  assert.notEqual(accountToken("a"), accountToken("b"));
  assert.equal(await hasPro("a", undefined), false);
  await assert.rejects(hasPro("a", "invalid"));
  for (const mode of ["resume", "import", "interview", "match"]) {
    const free = await reserveUsage("new", mode);
    assert.equal(free.usage.limit, mode === "match" ? 2 : 3);
    const pro = await reserveUsage("new", mode, new Date(), true);
    assert.equal(pro.usage.remaining, mode === "match" ? 48 : 28);
  }
});

test("a missing name or invalid section prevents a PDF import", () => {
  const candidate = { basics: { name: "Ola Example", phone: "", url: "", label: "", summary: "", email: "" },
    work: [], skills: [], education: [], projects: [] };
  assert.ok(validateResume(candidate));
  assert.equal(validateResume({ ...candidate, skills: ["Swift"] }), false);
  assert.equal(validateResume({ ...candidate, basics: { ...candidate.basics, name: "" } }), false);
});
