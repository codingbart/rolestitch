import test from "node:test";
import assert from "node:assert/strict";
import { Readable } from "node:stream";
import { analyzeProfile } from "../src/tailoring.ts";

const id = "private:" + crypto.randomUUID();
const details = { title: "iOS / Swift", description: "SwiftUI\nKraków" };
function request(privateJob, jobID = id) {
  const input = Readable.from([Buffer.from(JSON.stringify({
    jobID, privateJob, items: [{ id: "skills.0", text: "SwiftUI" }],
  }))]);
  input.headers = { "content-type": "application/json" };
  return input;
}

test("private jobs use supplied notes without fetching a posting and consume normal allowances", async t => {
  delete process.env.ANTHROPIC_API_KEY;
  const owner = crypto.randomUUID();
  let calls = 0;
  t.mock.method(globalThis, "fetch", async (url, options) => {
    assert.equal(url, "http://127.0.0.1:11434/api/chat");
    assert.ok(!options.body.includes("example.org"));
    calls++;
    const output = {
      checks: [{ quote: "SwiftUI", evidenceID: "skills.0" }],
      questions: Array.from({ length: 5 }, (_, i) => ({ question: "Example " + i, tip: "Prepare" })),
      selectedIDs: ["skills.0"],
    };
    return Response.json({ message: { content: JSON.stringify(output) } });
  });
  const result = await analyzeProfile(request({ ...details, url: "https://example.org" }), "match", owner);
  assert.equal(result.status, 200);
  assert.equal(result.body.revision, "8452b3cd280c4d2504dc9528ef7de65f041222fdd9857478830a150f26425764");
  assert.equal(result.body.usage.remaining, 1);
  assert.equal((await analyzeProfile(request(details), "interview", owner)).body.questions.length, 5);
  assert.deepEqual((await analyzeProfile(request(details), "resume", owner)).body.selectedIDs, ["skills.0"]);
  assert.equal(calls, 3);
});

test("reject empty notes, oversized imports and overrides of public listings before inference", async () => {
  for (const input of [request(undefined), request({ ...details, description: " " }),
    request({ ...details, description: "A".repeat(6201) }), request(details, "greenhouse:example:1"),
    request(details, "private:invalid")]) {
    assert.equal((await analyzeProfile(input, "match", "fixture")).status, 400);
  }
});
