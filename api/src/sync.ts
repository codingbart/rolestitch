import { createHash } from "node:crypto";
import { and, eq, lt, notInArray, sql } from "drizzle-orm";
import { boards as sources, jobs as postings } from "./schema.ts";
import { db, orm } from "./database.ts";
import { fetchBoards } from "./jobs.ts";
import { classify, normalized } from "./page.ts";

export async function syncJobs() {
  if (!orm) throw new Error("DATABASE_URL required");
  const boards = await fetchBoards();
  await orm.transaction(async tx => {
    const [lock] = await tx.execute(sql`select pg_try_advisory_xact_lock(70134028) as acquired`);
    if (!lock.acquired) return;
    const previous = await tx.select().from(sources);
    for (const { key, jobs, complete } of boards) {
      const [source, board] = key.split(":");
      const target = [sources.source, sources.board];
      if (!jobs || !complete) {
        await tx.insert(sources).values({ source, board, failed: true })
          .onConflictDoUpdate({ target, set: { failed: true } });
        continue;
      }

      const rows = [...new Map(jobs.map(job => [job.id, job])).values()].map(job => ({
        publicId: job.id, source, board, externalId: job.id.slice(key.length + 1),
        title: job.title, company: job.company, location: job.location,
        inPoland: job.inPoland, originalURL: job.originalURL, sourceUpdatedAt: job.updatedAt,
        level: job.level, mode: job.mode, postedAt: job.postedAt, revision: job.revision,
        description: job.description, specialties: classify(job.title),
        searchText: [job.title, job.company, job.location].map(normalized).join("\n"),
      }));
      const digest = createHash("sha256").update(JSON.stringify(rows)).digest("hex");
      const state = { digest, syncedAt: sql`now()`, failed: false };
      await tx.insert(sources).values({ source, board, ...state })
        .onConflictDoUpdate({ target, set: state });

      const active = and(eq(postings.source, source), eq(postings.board, board), eq(postings.isActive, true));
      const prior = previous.find(row => row.source === source && row.board === board);
      if (prior?.digest !== digest) {
        for (let i = 0; i < rows.length; i += 250) {
          await tx.insert(postings).values(rows.slice(i, i + 250)).onConflictDoUpdate({
            target: [postings.source, postings.board, postings.externalId],
            set: {
              title: sql`excluded.title`, company: sql`excluded.company`, location: sql`excluded.location`,
              inPoland: sql`excluded.in_poland`, originalURL: sql`excluded.original_url`,
              level: sql`excluded.level`, mode: sql`excluded.mode`, postedAt: sql`excluded.posted_at`, revision: sql`excluded.revision`,
              description: sql`excluded.description`, sourceUpdatedAt: sql`excluded.source_updated_at`,
              specialties: sql`excluded.specialties`, searchText: sql`excluded.search_text`,
              isActive: true, updatedAt: sql`now()`, lastSeenAt: sql`now()`,
            },
            setWhere: sql`not jobs.is_active or
              (jobs.level, jobs.mode, jobs.posted_at, jobs.revision,
               jobs.title, jobs.company, jobs.location, jobs.in_poland, jobs.original_url,
               jobs.description, jobs.source_updated_at, jobs.specialties, jobs.search_text)
              is distinct from
              (excluded.level, excluded.mode, excluded.posted_at, excluded.revision,
               excluded.title, excluded.company, excluded.location, excluded.in_poland, excluded.original_url,
               excluded.description, excluded.source_updated_at, excluded.specialties, excluded.search_text)`,
          });
        }
        // Only a successful snapshot can expire a job. Keep its final description and last sighting.
        await tx.update(postings).set({ isActive: false, updatedAt: sql`now()` })
          .where(and(active, notInArray(postings.externalId, rows.map(row => row.externalId))));
      }
      // A heartbeat changes no content timestamps, even when the board is unchanged.
      await tx.update(postings).set({ lastSeenAt: sql`now()` })
        .where(and(active, lt(postings.lastSeenAt, sql`now()`)));
    }
  });
  const healthy = boards.filter(board => board.complete).length;
  console.log(`Jobs sync: ${healthy}/${boards.length} boards available`);
  if (!healthy) throw new Error("All boards failed");
}

if (import.meta.main) {
  try {
    await syncJobs();
  } catch (error) {
    console.error("Sync failed", (error as NodeJS.ErrnoException).code);
    process.exitCode = 1;
  } finally {
    await db?.end();
  }
}
