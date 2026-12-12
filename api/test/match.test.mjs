import assert from "node:assert/strict";
import { Readable } from "node:stream";
import test from "node:test";
import { getJobFeed } from "../src/jobs.ts";
import { analyzeProfile } from "../src/tailoring.ts";

test("Lever jobs survive a partial outage and matches reference real quotes and profile items", async t => {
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
  t.mock.method(globalThis, "fetch", async url => {
    if (url.startsWith("http://127.0.0.1:11434/")) {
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
  const request = Readable.from([Buffer.from(JSON.stringify(body))]);
  request.headers = { "content-type": "application/json" };
  const result = await analyzeProfile(request, "match");
  assert.deepEqual(result, { status: 200, body: { checks: [supported, missing] } });
});
