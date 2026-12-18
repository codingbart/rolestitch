import { verifyWebhook } from "@clerk/backend/webhooks";
import type { IncomingMessage } from "node:http";
import { db } from "./database.ts";

export async function deletionEvent(request: IncomingMessage) {
  const signingSecret = process.env.CLERK_WEBHOOK_SIGNING_SECRET;
  if (!signingSecret || !db) { request.resume(); return 503; }
  const headers = new Headers();
  for (const name of ["svix-id", "svix-timestamp", "svix-signature"]) {
    const value = request.headers[name];
    if (typeof value !== "string") { request.resume(); return 400; }
    headers.set(name, value);
  }
  const chunks: Buffer[] = [];
  let size = 0;
  for await (const chunk of request.iterator({ destroyOnReturn: false })) {
    size += chunk.length;
    if (size > 65536) { request.resume(); return 413; }
    chunks.push(chunk);
  }
  const event = await verifyWebhook(new Request("https://localhost/clerk/events",
    { method: "POST", headers, body: Buffer.concat(chunks).toString() }), { signingSecret }).catch(() => null);
  if (!event) return 400;
  if (event.type !== "user.deleted") return 200;
  const owner = event.data.id;
  if (!owner || !event.data.deleted) return 400;
  await db.begin(async tx => {
    await tx`delete from rolestitch.profiles where owner = ${owner}`;
    await tx`delete from rolestitch.ai_usage where owner = ${owner}`;
  });
  return 200;
}
