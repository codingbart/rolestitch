CREATE TABLE "rolestitch"."profiles" (
	"owner" text PRIMARY KEY NOT NULL,
	"version" uuid DEFAULT gen_random_uuid() NOT NULL,
	"payload" text NOT NULL,
	"updated_at" timestamp with time zone DEFAULT now() NOT NULL
);
--> statement-breakpoint
ALTER TABLE "rolestitch"."profiles" ENABLE ROW LEVEL SECURITY;