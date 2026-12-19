# RoleStitch jobs API

The API combines 29 public boards from Greenhouse, Lever, Ashby and SmartRecruiters. See `src/jobs.ts` for the board list. The SmartRecruiters adapter in `src/poland.ts` requests Polish openings from CD PROJEKT RED, Bosch, METRO/MAKRO, JYSK and Accor. It loads descriptions on demand. Without PostgreSQL the API uses a temporary in-memory feed.

The specialty filter supports ten broad fields and eleven technology roles. The classifier matches title keywords, so jobs may match multiple fields or only be visible in the unfiltered feed. A successful board sync refreshes the stored classifications. The app applies the same rules to saved postings. Only the original employer link opens an external posting.

## Run locally

Use Node.js 22.18 or newer. From the repository root:

```sh
npm --prefix api ci
npm --prefix api start
```

## Clerk development setup

The iOS app uses ClerkKit and ClerkKitUI with the development instance by default. Set the Xcode build setting `ROLESTITCH_CLERK_KEY` to a live publishable key to select a matching live instance. The app has bundle ID `pl.teczka.app`. Its publishable test key is committed in `Teczka/Account/ClerkDevelopment.plist`. To set up the backend secret from a fresh checkout, authenticate the Clerk CLI on the Mac and run these commands from the repository root with access to the RoleStitch application.

```sh
npx -y clerk@latest auth login
npx -y clerk@latest env pull --app app_3NOULZ81q4mkdrChM1kDDnHu687 --instance dev --print | node api/scripts/clerk-development.mjs
```

The script writes the publishable key into the iOS development plist when it is missing. The backend reads its secret and issuer from the ignored `api/.env.clerk` file. The script refuses to overwrite an existing setup. Restart the API and rebuild the simulator app after setup. Production credentials and Apple signing capabilities require separate configuration.

Guests can browse jobs. Send the Clerk session token as `Authorization: Bearer <token>` for `GET /me`, all `/profile` operations and all four AI endpoints. The API returns 401 when authentication fails and 503 when verification is unconfigured. Native tokens may omit the origin. Configure trusted web origins explicitly with `CLERK_WEB_ORIGINS` (comma-separated) before enabling a web client.

The device keeps separate profiles, bookmarks and resume versions for each Clerk user. Existing data stays in guest mode. AI Match results are saved locally per account and job. The app compares the submitted profile items and the job revision before reusing a result. Opening a saved result does not call the model.

## PostgreSQL and Supabase

Run these commands from the `api` directory. Install dependencies with `npm ci`. Keep database credentials on the server only.

For Supabase use the session pooler URI on port 5432 as `DATABASE_URL` in the ignored `.env.supabase` file or the deployment environment. Percent-encode the password in the URI. Remote connections verify TLS certificates. The shared Supabase pooler uses the [Supabase Root 2021 CA](https://supabase-downloads.s3-ap-southeast-1.amazonaws.com/prod/ssl/prod-ca-2021.crt) stored under `certs/`. The Data API is unnecessary. The migration creates the private `rolestitch` schema with RLS enabled. Use a database owner for migration and a server role with appropriate schema and row access for runtime.

```sh
npm run migrate
npm run sync
npm start
```

Drizzle ORM uses postgres.js for typed reads and transactional board updates. The paginated feed keeps a single parameterized PostgreSQL query for totals and results. Edit `src/schema.ts`, run `npm run generate`, review the SQL under `drizzle/`, then run the migration on the intended database. The baseline uses idempotent DDL for existing installations and preserves the C collation on job IDs.

For local Docker development put a random hex password in `POSTGRES_PASSWORD` in `.env` and set `DATABASE_URL` there to `postgres://postgres:<same-password>@127.0.0.1:55432/postgres`. Use a separate file for the hosted database.

```sh
docker compose up -d --wait
node --env-file=.env src/migrate.ts
npm run start:local
```

In database mode, the API syncs at startup and every 15 minutes while running. Each complete board snapshot runs inside a transaction. The board digest skips redundant content writes. Changed boards use an upsert keyed by `(source, board, external_id)`. A missing job becomes inactive and a new listing with the same provider key reactivates the original UUID. Failed or malformed snapshots retain the previous jobs. Failed or stale boards set the partial flag. A cold database without a successful sync returns HTTP 503.

The boards and jobs tables use UUID primary keys. Jobs reference the unique source and board pair in `boards`. Use `jobs.id` for new internal references. The API continues to return `public_id` as `id` for bookmarks, saved resumes and pagination. The list excludes archived jobs. Details remain available by public ID with `isActive: false`.

`source_updated_at` retains provider ordering in milliseconds. `created_at` records insertion (migration time for pre-existing rows), `updated_at` tracks content and status changes, and `last_seen_at` tracks successful sightings. The trigram index requires `pg_trgm` in the `extensions` schema. Stop the old API before upgrading an existing deployment to migration 0001.

Run `npm test` with no database variables for unit tests. To include integration tests, set `TEST_DATABASE_URL` to an isolated local database named `rolestitch_test` on 127.0.0.1. Tests replace job data in that database.

## iOS and API endpoints

Open the shared `Teczka` scheme on an iOS simulator. All builds use the hosted API at `https://rolestitch-production.up.railway.app`. To point the app at another server, set the app's `RoleStitchJobsAPIURL` Info.plist key or set `ROLESTITCH_API_URL` in the Xcode scheme environment to an HTTPS base URL.

- `GET /jobs` returns 30 summaries by default. The response includes the filtered `total`, `partial` for unavailable boards, and `nextCursor` (null on the last page).
- For example, `GET /jobs?region=poland&specialty=Frontend&specialty=Backend&q=Warsaw&limit=20` searches titles, companies and locations. Regions are `all`, `poland` and `international`. Repeated specialty labels match any selected specialty. The limit accepts 1–100.
- Run migration 0003 and sync the boards before enabling advanced filters. The optional parameters are `level` (Junior, Mid, Senior, Lead), `mode` (Remote, Hybrid, On-site), `days` (1, 7, 30) and repeated `company` names. Unknown values stay in the unfiltered feed. Level comes from the title. Work mode uses Lever workplace type or title and location keywords. Publication time uses Greenhouse first publication or Lever creation time.
- The response includes all active company names. Each job includes a revision of its title and description, plus publication and first-seen timestamps in milliseconds. The iOS client keeps saved searches and hidden jobs on the device per account. Hidden and applied jobs are filtered locally.
- Pass `nextCursor` as the URL-encoded `cursor` parameter with the same filters to continue. Start over after changing filters. Jobs sort by newest timestamp and then ID. Refresh from the start to see new or updated postings.
- `GET /jobs/{id}` returns the plain-text job description.
- `HOST` and `PORT` configure the server listener. The defaults bind to localhost on port 8787.

## Generate a resume from a career profile

For local Claude testing, set `ANTHROPIC_API_KEY` in the ignored `api/.env` file and run `npm run start:local` from `api` with the local database running and migrated. Use the launch argument `RoleStitchLocalAPI` in the Debug simulator to connect to localhost on port 8787. Other launches use the configured HTTPS server or Railway. Keep credentials on the server.

With a key configured, the backend sends the job title, description excerpt and selected profile fields to Anthropic. Free text may contain personal information. The default model is `claude-haiku-5-5`. Override it with `ANTHROPIC_MODEL` for another model supporting structured JSON output. Failed calls return an error without a second provider call.

Without a key, start Ollama locally with the `qwen3:8b` model available:

```sh
ollama serve
```

If the model is missing, run `ollama pull qwen3:8b` in another terminal. Set `OLLAMA_MODEL` when running the API to use another locally installed model that supports structured output.

`POST /generate-resume` accepts a live job ID and profile items containing an ID and text. The model returns relevant item IDs. RoleStitch validates them and builds a new JSON Resume document on the device from existing profile text. Separate contact fields are not sent to the server. Review the generated resume before saving it.

## Check a profile against a job

`POST /match` uses the same JSON input as resume generation. For example, replace the job ID with one from `GET /jobs`.

```json
{"jobID":"greenhouse:example:123","items":[{"id":"skills.0","text":"SwiftUI"}]}
```

The response contains up to six checks. Each has a verbatim `quote` from the whitespace-normalized posting and an `evidenceID` pointing to a submitted item, or an empty string for unsupported requirements. The API discards unknown IDs and unverified quotes. The client calculates the fraction of checks with evidence and omits the score when there are no checks.

The model sees the first 6,200 characters of the description and up to 60 profile excerpts totaling 9,600 UTF-16 code units. It can miss relevant evidence or misinterpret a requirement. The score only describes the selected checks. Match and resume requests share one model slot per API process and return HTTP 429 when busy.

## Candidate data

Migration 0004 adds a private, versioned cloud copy per Clerk account. The app uploads only after confirmation. The server stores base64 JSON in PostgreSQL, which is readable by database administrators. Avoid logging request bodies. The 8 MiB request limit includes the base64 encoding.

- `GET /profile` returns an empty object or the latest payload, version and timestamp.
- `PUT /profile` takes the authenticated owner, base64 payload and expected version. Use null for creation.
- `DELETE /profile` takes the authenticated owner and expected version. A stale write or delete returns 409. Refresh before choosing which copy to keep.
- `GET /jobs?after=1767225600000` filters by first discovery in Unix milliseconds. Saved searches and alert settings remain local.
- `POST /import-resume` accepts reviewed PDF text in `text` up to 24,000 UTF-16 units. This operation requires Anthropic and may include contact details.
- `POST /interview` takes the same input as Match and returns five questions with preparation tips.
- `POST /interview-review` accepts `jobID`, an empty `items` array and exactly five `answers` records. Each record contains a distinct `question` up to 600 UTF-16 units and a nonempty `answer` up to 1,200 units. Private postings require `privateJob`. The response contains one observation and suggestion per question in order, and the remaining review allowance. The request sends no profile items. Avoid logging questions, answers or provider responses.

## AI usage limits

Run migration 0002 before serving AI requests. PostgreSQL keeps one counter per verified Clerk user ID and operation in `rolestitch.ai_usage`. The table stores the count and reset time. Profile text and analysis results stay out of this table.

| Operation | Free | Pro | Reset in UTC |
| --- | --- | --- | --- |
| `POST /match` | 5 | 50 | Daily at midnight |
| `POST /generate-resume` | 3 | 30 | First day of each month |
| `POST /import-resume` | 3 | 30 | First day of each month |
| `POST /interview` | 3 | 30 | First day of each month |
| `POST /interview-review` | 3 | 30 | First day of each month |

The client sends a signed StoreKit transaction in `X-Apple-Transaction`. The API verifies the signature, app, product, account token and active subscription with Apple. Each operation has one usage counter shared across plan changes. See [release setup](../RELEASE.md) for configuration.

The server reserves a slot atomically before calling the model and releases it on model errors and empty results. A process crash during inference can leave a reservation counted until reset. Nonempty results include a `usage` object with `limit`, `remaining` and an ISO 8601 `resetsAt`. Exhausted allowances return HTTP 429 with `error: "usage_limit"`, `usage` and, except for PDF import, a `Retry-After` header in seconds. A busy model returns `generation_busy` separately.

Set `NODE_ENV=production` and `DATABASE_URL` on the server. In production, AI requests fail closed without a database. Local development without PostgreSQL uses per-process counters that reset on restart.

## Private jobs

The authenticated match, resume and interview endpoints also accept `jobID` in the form `private:<UUID>` with a `privateJob` object containing `title` and `description`. The limits are 180 and 6,200 UTF-16 units respectively. The API skips listing lookup and applies the same model validation and quotas. It never fetches a user-supplied URL or publishes the job to the feed. A private entry is included in the owner's profile snapshot when they use Cloud Sync.
