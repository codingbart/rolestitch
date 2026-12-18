CREATE TABLE "rolestitch"."ai_usage" (
	"owner" text NOT NULL,
	"operation" text NOT NULL,
	"resets_at" timestamp with time zone NOT NULL,
	"used" integer NOT NULL,
	CONSTRAINT "ai_usage_owner_operation_pk" PRIMARY KEY("owner","operation"),
	CONSTRAINT "ai_usage_nonnegative" CHECK ("rolestitch"."ai_usage"."used" >= 0)
);
--> statement-breakpoint
ALTER TABLE "rolestitch"."ai_usage" ENABLE ROW LEVEL SECURITY;