import assert from "node:assert/strict";
import test from "node:test";
import { askClaude } from "../src/claude.ts";

test("Claude receives structured output instructions and profile excerpts as user data", async t => {
  const format = { type: "object", properties: {}, additionalProperties: false };
  t.mock.method(globalThis, "fetch", async (url, options) => {
    assert.equal(url, "https://api.anthropic.com/v1/messages");
    assert.equal(options.headers["x-api-key"], "test-key");
    assert.equal(options.redirect, "error");
    const payload = JSON.parse(options.body);
    assert.deepEqual(payload.output_config.format, { type: "json_schema", schema: format });
    assert.equal(payload.system, "select");
    assert.deepEqual(payload.messages, [{ role: "user", content: "sample" }]);
    return Response.json({ stop_reason: "end_turn", content: [
      { type: "thinking" }, { type: "text", text: '{"selectedIDs":["skills.0"]}' },
    ] });
  });
  assert.deepEqual(await askClaude("test-key", "select", "sample", format), { selectedIDs: ["skills.0"] });
});

test("incomplete or refused Claude responses cannot be counted as successful matches", async t => {
  for (const stop_reason of ["max_tokens", "refusal"]) {
    t.mock.method(globalThis, "fetch", async () => Response.json({
      stop_reason, content: [{ type: "text", text: '{"checks":[]}' }],
    }));
    await assert.rejects(askClaude("test-key", "match", "sample", {}), /Incomplete/);
  }
});
