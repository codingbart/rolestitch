import test from "node:test";
import assert from "node:assert/strict";
import { generateKeyPairSync, sign } from "node:crypto";
import { authenticate } from "../src/auth.ts";

const { publicKey, privateKey } = generateKeyPairSync("rsa", { modulusLength: 2048 });
const options = {
  jwtKey: publicKey.export({ type: "spki", format: "pem" }),
  issuer: "https://example.clerk.accounts.dev",
  webOrigins: ["https://example.org"],
};

function session(overrides = {}) {
  const now = Math.floor(Date.now() / 1000);
  const claims = { sub: "user_fixture", sid: "sess_fixture", iss: options.issuer, iat: now,
    nbf: now - 5, exp: now + 60, ...overrides };
  const payload = [{ alg: "RS256", typ: "JWT", kid: "fixture", cat: "cl_B7d4PD111AAA" }, claims]
    .map(item => Buffer.from(JSON.stringify(item)).toString("base64url")).join(".");
  return "Bearer " + payload + "." + sign("sha256", Buffer.from(payload), privateKey).toString("base64url");
}

test("accepts signed native sessions and explicitly trusted web origins", async () => {
  for (const claims of [{}, { azp: options.webOrigins[0] }]) {
    assert.deepEqual(await authenticate(session(claims), options), { status: 200, userId: "user_fixture" });
  }
});

test("rejects missing, invalid, foreign, expired, pending or non-session credentials", async () => {
  for (const input of [undefined, "Bearer invalid", session() + "invalid", session({ azp: "https://other.example" }),
    session({ iss: "https://wrong.example" }), session({ exp: 1 }), session({ sts: "pending" }), session({ sid: null })]) {
    assert.equal((await authenticate(input, options)).status, 401);
  }
  assert.equal((await authenticate(session(), { webOrigins: [] })).status, 503);
});
