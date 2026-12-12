-- Retain provider IDs, timestamps and the C collation used by outstanding cursors.
SET LOCAL lock_timeout = '10s';
--> statement-breakpoint
SELECT pg_advisory_xact_lock(70134028);
--> statement-breakpoint
CREATE SCHEMA IF NOT EXISTS extensions;
--> statement-breakpoint
CREATE EXTENSION IF NOT EXISTS pg_trgm WITH SCHEMA extensions;
--> statement-breakpoint
ALTER TABLE rolestitch.boards DROP CONSTRAINT boards_pkey,
  ADD COLUMN id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  ADD COLUMN source text;
--> statement-breakpoint
UPDATE rolestitch.boards SET source = split_part(board, ':', 1), board = split_part(board, ':', 2);
--> statement-breakpoint
ALTER TABLE rolestitch.boards ALTER COLUMN source SET NOT NULL,
  ADD CONSTRAINT boards_origin UNIQUE (source, board);
--> statement-breakpoint
ALTER TABLE rolestitch.jobs RENAME COLUMN id TO public_id;
--> statement-breakpoint
ALTER TABLE rolestitch.jobs RENAME COLUMN updated_at TO source_updated_at;
--> statement-breakpoint
ALTER TABLE rolestitch.jobs DROP CONSTRAINT jobs_pkey,
  ADD COLUMN id uuid DEFAULT gen_random_uuid() PRIMARY KEY,
  ADD COLUMN source text,
  ADD COLUMN external_id text,
  ADD COLUMN is_active boolean NOT NULL DEFAULT true,
  ADD COLUMN created_at timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN updated_at timestamptz NOT NULL DEFAULT now(),
  ADD COLUMN last_seen_at timestamptz NOT NULL DEFAULT now();
--> statement-breakpoint
UPDATE rolestitch.jobs j SET source = b.source, board = b.board,
  external_id = split_part(j.public_id, ':', 3),
  last_seen_at = coalesce(b.synced_at, now())
FROM rolestitch.boards b WHERE j.board = b.source || ':' || b.board;
--> statement-breakpoint
ALTER TABLE rolestitch.jobs ALTER COLUMN source SET NOT NULL,
  ALTER COLUMN external_id SET NOT NULL,
  ADD CONSTRAINT jobs_public_id UNIQUE (public_id),
  ADD CONSTRAINT jobs_origin UNIQUE (source, board, external_id),
  ADD CONSTRAINT jobs_public_identity CHECK (public_id = source || ':' || board || ':' || external_id),
  ADD CONSTRAINT jobs_board_fk FOREIGN KEY (source, board) REFERENCES rolestitch.boards(source, board);
--> statement-breakpoint
DROP INDEX rolestitch.jobs_page, rolestitch.jobs_region, rolestitch.jobs_board;
--> statement-breakpoint
CREATE INDEX jobs_active_page ON rolestitch.jobs (source_updated_at DESC, public_id) WHERE is_active;
--> statement-breakpoint
CREATE INDEX jobs_active_region ON rolestitch.jobs (in_poland, source_updated_at DESC, public_id) WHERE is_active;
--> statement-breakpoint
CREATE INDEX jobs_search ON rolestitch.jobs USING gin (search_text extensions.gin_trgm_ops) WHERE is_active;
