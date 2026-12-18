import { sql } from "drizzle-orm";
import { bigint, boolean, check, foreignKey, index, integer, pgSchema, primaryKey, text, timestamp, unique, uuid } from "drizzle-orm/pg-core";

const roleStitch = pgSchema("rolestitch");
const instant = (name: string) => timestamp(name, { withTimezone: true }).defaultNow().notNull();

export const boards = roleStitch.table("boards", {
  id: uuid("id").defaultRandom().primaryKey(),
  source: text("source").notNull(),
  board: text("board").notNull(),
  digest: text("digest"),
  syncedAt: timestamp("synced_at", { withTimezone: true }),
  failed: boolean("failed").notNull(),
}, table => [
  unique("boards_origin").on(table.source, table.board),
]).enableRLS();

export const jobs = roleStitch.table("jobs", {
  id: uuid("id").defaultRandom().primaryKey(),
  publicId: text("public_id").notNull().unique("jobs_public_id"),
  source: text("source").notNull(),
  board: text("board").notNull(),
  externalId: text("external_id").notNull(),
  title: text("title").notNull(),
  company: text("company").notNull(),
  location: text("location").notNull(),
  inPoland: boolean("in_poland").notNull(),
  originalURL: text("original_url").notNull(),
  description: text("description").notNull(),
  level: text("level"),
  mode: text("mode"),
  postedAt: bigint("posted_at", { mode: "number" }),
  revision: text("revision"),
  sourceUpdatedAt: bigint("source_updated_at", { mode: "number" }).notNull(),
  searchText: text("search_text").notNull(),
  specialties: text("specialties").array().notNull(),
  isActive: boolean("is_active").default(true).notNull(),
  createdAt: instant("created_at"),
  updatedAt: instant("updated_at"),
  lastSeenAt: instant("last_seen_at"),
}, table => [
  unique("jobs_origin").on(table.source, table.board, table.externalId),
  foreignKey({ name: "jobs_board_fk", columns: [table.source, table.board],
    foreignColumns: [boards.source, boards.board] }),
  check("jobs_public_identity", sql`${table.publicId} = ${table.source} || ':' || ${table.board} || ':' || ${table.externalId}`),
  index("jobs_active_page").on(table.sourceUpdatedAt.desc(), table.publicId).where(sql`is_active`),
  index("jobs_active_region").on(table.inPoland, table.sourceUpdatedAt.desc(), table.publicId).where(sql`is_active`),
  index("jobs_specialties").using("gin", table.specialties),
  index("jobs_search").using("gin", table.searchText.op("gin_trgm_ops")).where(sql`is_active`),
]).enableRLS();

export const aiUsage = roleStitch.table("ai_usage", {
  owner: text("owner").notNull(),
  operation: text("operation").notNull(),
  resetsAt: timestamp("resets_at", { withTimezone: true }).notNull(),
  used: integer("used").notNull(),
}, table => [
  primaryKey({ columns: [table.owner, table.operation] }),
  check("ai_usage_nonnegative", sql`${table.used} >= 0`),
]).enableRLS();

export const profiles = roleStitch.table("profiles", {
  owner: text("owner").primaryKey(),
  version: uuid("version").defaultRandom().notNull(),
  payload: text("payload").notNull(),
  updatedAt: instant("updated_at"),
}).enableRLS();
