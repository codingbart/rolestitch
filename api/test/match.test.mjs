import assert from "node:assert/strict";
import { Readable } from "node:stream";
import test from "node:test";
import { getJobFeed } from "../src/jobs.ts";
import { analyzeProfile } from "../src/tailoring.ts";

test("Lever jobs survive a partial outage and matches reference real quotes and profile items", async t => {
  delete process.env.ANTHROPIC_API_KEY;
  const posting = {
    id: "11111111-2222-3333-4444-555555555555",
    hostedUrl: "https://jobs.lever.co/example/123",
    text: "Mobile developer",
    categories: { allLocations: ["Berlin", "Warsaw"] },
    descriptionPlain: "Build apps",
    lists: [{ text: "Skills", content: "<li>SwiftUI</li><li>Kotlin</li>" }],
  };
  const supported = { quote: "SwiftUI", evidenceID: "skills.0" };
  const missing = { quote: "Kotlin", evidenceID: "" };
  let model = "ok";
  t.mock.method(globalThis, "fetch", async url => {
    if (url.startsWith("http://127.0.0.1:11434/")) {
      if (model === "invented") return Response.json({ message: { content: '{"selectedIDs":["skills.999"]}' } });
      if (model === "repeated") return Response.json({ message: { content: JSON.stringify({
        questions: Array(5).fill({ question: "Why Swift?", tip: "Give an example." }),
      }) } });
      if (model === "resume") return Response.json({ message: { content: '{"selectedIDs":["skills.0"]}' } });
      if (model === "offline") return new Response(null, { status: 503 });
      if (model === "empty") return Response.json({ message: { content: '{"checks":[]}' } });
      const checks = [supported, supported, missing,
        { quote: "Python", evidenceID: "" }, { quote: "Build apps", evidenceID: "skills.9" }];
      return Response.json({ message: { content: JSON.stringify({ checks }) } });
    }
    if (url.startsWith("https://api.lever.co/")) {
      return Response.json([posting, { ...posting, hostedUrl: "http://example.org" }]);
    }
    return new Response(null, { status: 503 });
  });
  const { jobs, partial } = await getJobFeed();
  assert.equal(partial, true);
  assert.ok(jobs.length > 0);
  assert.ok(jobs.every(job => job.inPoland && job.originalURL === posting.hostedUrl));
  const body = { jobID: jobs[0].id, items: [{ id: "skills.0", text: "SwiftUI" }] };
  function request() {
    const request = Readable.from([Buffer.from(JSON.stringify(body))]);
    request.headers = { "content-type": "application/json" };
    return request;
  }
  model = "offline";
  assert.equal((await analyzeProfile(request(), "match", "user_one")).status, 503);
  model = "empty";
  assert.deepEqual((await analyzeProfile(request(), "match", "user_one")).body.checks, []);
  model = "ok";
  for (let remaining = 1; remaining >= 0; remaining--) {
    const result = await analyzeProfile(request(), "match", "user_one");
    assert.equal(result.status, 200);
    assert.deepEqual(result.body.checks, [supported, missing]);
    assert.equal(result.body.usage.remaining, remaining);
  }
  const denied = await analyzeProfile(request(), "match", "user_one");
  assert.equal(denied.status, 429);
  assert.equal(denied.body.usage.limit, 2);
  assert.equal(denied.body.usage.remaining, 0);
  assert.equal(denied.body.error, "usage_limit");
  assert.ok(denied.retryAfter > 0);
  assert.equal((await analyzeProfile(request(), "match", "user_two")).status, 200);
  model = "invented";
  assert.equal((await analyzeProfile(request(), "resume", "user_one")).status, 503);
  model = "repeated";
  assert.equal((await analyzeProfile(request(), "interview", "user_one")).status, 503);
  model = "resume";
  for (let remaining = 2; remaining >= 0; remaining--) {
    const result = await analyzeProfile(request(), "resume", "user_one");
    assert.deepEqual(result.body.selectedIDs, ["skills.0"]);
    assert.equal(result.body.usage.remaining, remaining);
  }
  assert.equal((await analyzeProfile(request(), "resume", "user_one")).body.error, "usage_limit");
});
