import test from "node:test";
import assert from "node:assert/strict";
import { classify } from "../src/page.ts";
import { fetchBoards } from "../src/jobs.ts";

test("broad fields and specific tech roles overlap where appropriate", () => {
  for (const [title, label] of [
    ["Mobile Engineer", "IT & Technology"], ["Senior Sales Representative", "Marketing & Sales"],
    ["Financial Analyst", "Finance & Accounting"], ["Physiotherapist", "Healthcare"],
    ["Warehouse Associate", "Logistics"], ["Civil Engineer", "Construction"],
    ["Sous Chef", "Hospitality"], ["Store Manager", "Retail"],
    ["Math Teacher", "Education"], ["Executive Assistant", "Administration"],
  ]) assert.ok(classify(title).includes(label), title);
  assert.ok(classify("Mobile Engineer").includes("Mobile"));
  assert.ok(!classify("Auditor").includes("IT & Technology"));
});

test("Ashby retains secondary locations and excludes unlisted or invalid postings", async t => {
  const id = "11111111-2222-3333-4444-555555555555";
  const posting = {
    id, isListed: true, jobUrl: "https://jobs.ashbyhq.com/alan/" + id,
    title: "Physiotherapist", descriptionPlain: "Example clinic", location: "Berlin",
    secondaryLocations: [{ location: "Warsaw" }], publishedAt: "2026-01-01T00:00:00Z",
    workplaceType: "Hybrid",
  };
  t.mock.method(globalThis, "fetch", async url => {
    if (url.endsWith("/alan")) return Response.json({ jobs: [posting, { ...posting, isListed: false }] });
    if (url.endsWith("/preply")) return Response.json({ jobs: [{ ...posting, jobUrl: "https://example.com" }] });
    return new Response(null, { status: 503 });
  });
  const boards = await fetchBoards();
  const result = boards.find(board => board.key === "ashby:alan");
  assert.equal(result.complete, true);
  assert.equal(result.jobs.length, 1);
  assert.equal(result.jobs[0].inPoland, true);
  assert.equal(result.jobs[0].mode, "Hybrid");
  assert.equal(result.jobs[0].id, "ashby:alan:" + id);
  assert.equal(boards.find(board => board.key === "ashby:preply").complete, false);
});
