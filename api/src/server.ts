import { deletionEvent } from "./deletion.ts";
import { canSell, hasPro } from "./subscriptions.ts";
import { importResume } from "./importResume.ts";
import { profileRequest } from "./profile.ts";
import { createServer } from "node:http";
import { db, listJobs, lookupJob } from "./database.ts";
import { syncJobs } from "./sync.ts";
import { authenticate } from "./auth.ts";
import { postingRevision } from "./jobDetails.ts";
import { analyzeProfile } from "./tailoring.ts";

const port = Number(process.env.PORT ?? 8787);
const host = process.env.HOST ?? "127.0.0.1";

createServer(async (request, response) => {
  const send = (status: number, body: unknown) => {
    response.writeHead(status, {
      "Content-Type": "application/json; charset=utf-8",
      "Access-Control-Allow-Origin": "*",
    });
    response.end(JSON.stringify(body));
  };

  const url = URL.parse(request.url ?? "/", "http://localhost");
  if (url?.pathname === "/clerk/events" && request.method === "POST") {
    try { send(await deletionEvent(request), {}); }
    catch { send(503, {}); }
    return;
  }
  const account = request.method === "GET" && url?.pathname === "/me";
  const analysis = request.method === "POST" && url && ["/generate-resume", "/match", "/interview", "/interview-review", "/import-resume"].includes(url.pathname);
  const profile = url?.pathname === "/profile" && ["GET", "PUT", "DELETE"].includes(request.method ?? "");
  if (url && (account || analysis || profile)) {
    response.setHeader("Cache-Control", "no-store");
    const session = await authenticate(request.headers.authorization);
    if (session.status !== 200) {
      request.resume();
      if (session.status === 401) response.setHeader("WWW-Authenticate", "Bearer");
      send(session.status, { error: session.status === 401 ? "sign_in_required" : "auth_unavailable" });
      return;
    }
    if (profile) {
      try {
        const result = await profileRequest(request, session.userId);
        send(result.status, result.body);
      } catch { send(503, { error: "sync_unavailable" }); }
      return;
    }
    if (account) {
      send(200, { userId: session.userId, subscriptions: canSell() });
      return;
    }
    let pro: boolean;
    try {
      const receipt = request.headers["x-apple-transaction"];
      pro = await hasPro(session.userId, typeof receipt === "string" ? receipt : undefined);
    } catch {
      request.resume();
      send(503, { error: "subscription_unavailable" });
      return;
    }
    if (url.pathname === "/import-resume") {
      try {
        const result = await importResume(request, session.userId, pro);
        send(result.status, result.body);
      } catch { send(503, { error: "import_unavailable" }); }
      return;
    }
    const mode = url.pathname === "/interview-review" ? "review" :
      url.pathname === "/match" ? "match" : url.pathname === "/interview" ? "interview" : "resume";
    const result = await analyzeProfile(request, mode, session.userId, pro);
    if (result.retryAfter) response.setHeader("Retry-After", result.retryAfter);
    send(result.status, result.body);
    return;
  }

  if (request.method !== "GET" || !url) {
    send(404, { error: "not_found" });
    return;
  }

  try {
    if (url.pathname === "/jobs") {
      const page = await listJobs(url.searchParams);
      if (!page) send(400, { error: "invalid_job_query" });
      else send(200, page);
      return;
    }

    const match = /^\/jobs\/((?:greenhouse|smart):[a-z0-9]+:[0-9]+|(?:lever|ashby):[a-z0-9]+:[a-f0-9-]{36})$/.exec(url.pathname);
    if (match) {
      const job = await lookupJob(match[1]);
      if (job) {
        send(200, { description: job.description, isActive: job.isActive, revision: postingRevision(job) });
        return;
      }
    }

    send(404, { error: "not_found" });
  } catch (error) {
    console.error("Job lookup failed", (error as NodeJS.ErrnoException).code);
    send(503, { error: "job_feed_unavailable" });
  }
}).listen(port, host, () => {
  console.log(`RoleStitch API listening on http://${host}:${port}`);
});


if (db) {
  async function refresh() {
    try {
      await syncJobs();
      if (db) await db`delete from rolestitch.ai_usage where resets_at <= now()`;
    } catch (error) {
      console.error("Job sync failed", (error as NodeJS.ErrnoException).code);
    } finally {
      setTimeout(refresh, 15 * 60_000).unref();
    }
  }
  void refresh();
}
