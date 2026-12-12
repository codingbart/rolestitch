-- Preserve the existing jobs schema and deterministic cursor ordering on first adoption.
create schema if not exists rolestitch;
--> statement-breakpoint
revoke all on schema rolestitch from public;
--> statement-breakpoint

create table if not exists rolestitch.jobs (
  id text collate "C" primary key,
  board text not null,
  title text not null,
  company text not null,
  location text not null,
  in_poland boolean not null,
  original_url text not null,
  description text not null,
  updated_at bigint not null,
  search_text text not null,
  specialties text[] not null
);
--> statement-breakpoint
create index if not exists jobs_page on rolestitch.jobs (updated_at desc, id);
--> statement-breakpoint
create index if not exists jobs_region on rolestitch.jobs (in_poland, updated_at desc, id);
--> statement-breakpoint
create index if not exists jobs_specialties on rolestitch.jobs using gin (specialties);
--> statement-breakpoint
create index if not exists jobs_board on rolestitch.jobs (board);
--> statement-breakpoint

create table if not exists rolestitch.boards (
  board text primary key,
  digest text,
  synced_at timestamptz,
  failed boolean not null
);
--> statement-breakpoint
alter table rolestitch.jobs enable row level security;
--> statement-breakpoint
alter table rolestitch.boards enable row level security;
