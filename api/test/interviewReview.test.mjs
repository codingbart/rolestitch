import test from "node:test";
import assert from "node:assert/strict";
import { Readable } from "node:stream";
import { analyzeProfile } from "../src/tailoring.ts";

const answers = Array.from({ length: 5 }, (_, i) => ({ question: "Scenario " + i, answer: "I tested a change." }));
function request(rows) {
  const stream = Readable.from([Buffer.from(JSON.stringify({
    jobID: "private:" + crypto.randomUUID(), privateJob: { title: "Tester", description: "Testing" },
    items: [], answers: rows,
  }))]);
  stream.headers = { "content-type": "application/json" };
  return stream;
}

test("review rejects invalid input, releases failed calls and bills one successful batch", async t => {
  delete process.env.ANTHROPIC_API_KEY;
  const owner = crypto.randomUUID();
  const review = rows => analyzeProfile(request(rows), "review", owner);
  let calls = 0;
  t.mock.method(globalThis, "fetch", async (_, options) => {
    const prompt = JSON.parse(JSON.parse(options.body).messages[1].content);
    assert.deepEqual(prompt.items, []);
    assert.deepEqual(prompt.answers, answers);
    calls++;
    const feedback = answers.map((_, index) => ({
      index: calls === 1 ? 0 : index, observation: "Clear.", suggestion: "Give an outcome.",
    }));
    return Response.json({ message: { content: JSON.stringify({ feedback }) } });
  });
  for (const rows of [[], answers.slice(1), Array(5).fill(answers[0]),
    answers.map(row => ({ ...row, answer: " " })), answers.map(row => ({ ...row, answer: "x".repeat(1201) }))])
    assert.equal((await review(rows)).status, 400);
  assert.equal(calls, 0);
  assert.equal((await review(answers)).status, 503);
  for (const left of [2, 1, 0]) {
    const result = await review(answers);
    assert.equal(result.status, 200);
    assert.equal(result.body.feedback.length, 5);
    assert.equal(result.body.usage.remaining, left);
  }
  assert.equal((await review(answers)).status, 429);
  assert.equal(calls, 4);
});
