import { fileURLToPath } from "node:url";
import { migrate } from "drizzle-orm/postgres-js/migrator";
import { db, orm } from "./database.ts";

if (!db || !orm) throw new Error("DATABASE_URL required");
try {
  const path = fileURLToPath(new URL("../drizzle", import.meta.url));
  await migrate(orm, { migrationsFolder: path, migrationsSchema: "rolestitch" });
  console.log("Job schema ready");
} catch (error) {
  console.error("Migration failed", (error as NodeJS.ErrnoException).code ?? (error as { cause?: NodeJS.ErrnoException }).cause?.code);
  process.exitCode = 1;
} finally {
  await db.end();
}
