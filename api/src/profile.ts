import type { IncomingMessage } from "node:http";
import { db } from "./database.ts";

export async function readJSON(request: IncomingMessage, limit: number) {
  if (!/^application\/json(?:;|$)/i.test(request.headers["content-type"] ?? "")) {
    request.resume();
    return;
  }
  let size = 0;
  const chunks: Buffer[] = [];
  for await (const chunk of request.iterator({ destroyOnReturn: false })) {
    size += chunk.length;
    if (size > limit) { request.resume(); return; }
    chunks.push(chunk);
  }
  try { return JSON.parse(Buffer.concat(chunks).toString()) as unknown; }
  catch { return; }
}

export async function profileRequest(request: IncomingMessage, owner: string) {
  if (!db) throw new Error("Missing database");
  if (request.method === "GET") {
    const [row] = await db`select version, payload, updated_at as "updatedAt" from rolestitch.profiles where owner = ${owner}`;
    return { status: 200, body: row ?? {} };
  }
  const input = await readJSON(request, 8 * 1024 * 1024);
  if (!input || typeof input !== "object" || !("owner" in input) || input.owner !== owner ||
      !("version" in input) || (input.version !== null && (typeof input.version !== "string" ||
      !/^[a-f0-9]{8}-(?:[a-f0-9]{4}-){3}[a-f0-9]{12}$/i.test(input.version)))) {
    return { status: 400, body: { error: "invalid_snapshot" } };
  }
  const version = input.version;
  if (request.method === "DELETE") {
    const rows = await db`delete from rolestitch.profiles where owner = ${owner} and version = ${version} returning owner`;
    return { status: rows.length ? 200 : 409, body: {} };
  }
  if (!("payload" in input) || typeof input.payload !== "string" || !input.payload ||
      !/^[a-zA-Z0-9+/]+={0,2}$/.test(input.payload)) return { status: 400, body: { error: "invalid_payload" } };
  const [row] = version === null
    ? await db`insert into rolestitch.profiles (owner,payload) values (${owner},${input.payload})
        on conflict do nothing returning version`
    : await db`update rolestitch.profiles set payload = ${input.payload}, version = gen_random_uuid(), updated_at = now()
        where owner = ${owner} and version = ${version} returning version`;
  return { status: row ? 200 : 409, body: row ?? { error: "conflict" } };
}
