import { smartDescription } from "./poland.ts";
import { readFileSync } from "node:fs";
import { eq } from "drizzle-orm";
import { drizzle } from "drizzle-orm/postgres-js";
import { jobs } from "./schema.ts";
import postgres from "postgres";
import { getJobFeed, type Job } from "./jobs.ts";
import { jobPage, parsePage } from "./page.ts";

const url = process.env.DATABASE_URL;
function databaseTLS(connection: string) {
  const host = new URL(connection).hostname;
  if (["localhost", "127.0.0.1"].includes(host)) return false;
  if (host.endsWith(".pooler.supabase.com")) {
    const ca = readFileSync(new URL("../certs/supabase-root-2021.crt", import.meta.url));
    return { ca, servername: host, rejectUnauthorized: true };
  }
  return { rejectUnauthorized: true };
}

export const db = url ? postgres(url, {
  max: 3, idle_timeout: 30, connect_timeout: 10, prepare: false,
  ssl: databaseTLS(url),
  onnotice: () => {},
}) : undefined;

export const orm = db ? drizzle(db) : undefined;

export async function lookupJob(id: string) {
  if (!orm) {
    const job = (await getJobFeed()).jobs.find(job => job.id === id);
    if (job && id.startsWith("smart:")) return { ...job, ...await smartDescription(id) };
    return job && { ...job, isActive: true };
  }
  const [job] = await orm.select({ title: jobs.title, description: jobs.description, isActive: jobs.isActive })
    .from(jobs).where(eq(jobs.publicId, id)).limit(1);
  if (job?.isActive && id.startsWith("smart:")) return { ...job, ...await smartDescription(id) };
  return job;
}

export async function listJobs(params: URLSearchParams) {
  const page = parsePage(params);
  if (!page) return;
  if (!db) {
    const feed = await getJobFeed();
    return { ...jobPage(feed.jobs, params), partial: feed.partial };
  }

  const sql = db;
  const { query, region, filters, key, size } = page;
  const pattern = "%" + query.replace(/[!%_]/g, "!$&") + "%";
  const where = sql`where is_active
    ${region === "all" ? sql`` : sql`and in_poland = ${region === "poland"}`}
    ${query ? sql`and search_text like ${pattern} escape '!'` : sql``}
    ${page.after ? sql`and created_at > to_timestamp(${page.after}::double precision / 1000)` : sql``}
    ${page.level ? sql`and level = ${page.level}` : sql``}
    ${page.mode ? sql`and mode = ${page.mode}` : sql``}
    ${page.since ? sql`and posted_at >= ${page.since}` : sql``}
    ${page.companies.length ? sql`and company = any(${page.companies}::text[])` : sql``}
    ${filters.length ? sql`and specialties && ${filters}::text[]` : sql``}`;
  const after = key ? sql`and (source_updated_at < ${key[1]} or (source_updated_at = ${key[1]} and public_id > ${key[2]}))` : sql``;
  const [result] = await sql<{ total: number; partial: boolean; ready: boolean; companies: string[]; rows: (Job & { stamp: number })[] }[]>`
    select array(select distinct company from rolestitch.jobs where is_active order by company) as companies,
      (select count(*)::int from rolestitch.jobs ${where}) as total,
      (select exists(select 1 from rolestitch.boards where synced_at is not null)) as ready,
      (select bool_or(failed or synced_at < now() - interval '45 minutes') from rolestitch.boards) as partial,
      coalesce((select json_agg(j order by stamp desc, id) from (
        select public_id as id, title, company, location, in_poland as "inPoland", original_url as "originalURL",
               level, mode, posted_at as "postedAt", revision, floor(extract(epoch from created_at)*1000) as "firstSeen",
               source_updated_at as stamp
        from rolestitch.jobs ${where} ${after} order by source_updated_at desc, public_id limit ${size + 1}
      ) j), '[]'::json) as rows`;
  if (!result.ready) throw new Error("Initial sync pending");
  const last = result.rows[size - 1];
  return {
    jobs: result.rows.slice(0, size).map(({ stamp, ...job }) => job),
    companies: result.companies, total: result.total, partial: result.partial,
    nextCursor: result.rows.length > size ? `${last.stamp}:${last.id}` : null,
  };
}
