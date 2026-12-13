# RoleStitch jobs API

The API reads published jobs from the Greenhouse boards for Box, RTB House, Capco, Addepar, Affirm, Discord and Pinterest, plus the Lever boards for Palantir and Airalo. It supports PostgreSQL storage and returns links to the original postings. Without a database connection it uses a temporary in-memory feed.

## Run locally

Use Node.js 22.18 or newer. From the repository root:

```sh
npm --prefix api ci
npm --prefix api start
```

## Clerk development setup

The iOS app uses ClerkKit and ClerkKitUI with the development instance in every build. The app has bundle ID `pl.teczka.app`. Its publishable test key is committed in `Teczka/Account/ClerkDevelopment.plist`. To set up the backend secret from a fresh checkout, authenticate the Clerk CLI on the Mac and run these commands from the repository root with access to the RoleStitch application.

```sh
npx -y clerk@latest auth login
npx -y clerk@latest env pull --app app_3NOULZ81q4mkdrChM1kDDnHu687 --instance dev --print | node api/scripts/clerk-development.mjs
```

The script writes the publishable key into the iOS development plist when it is missing. The backend reads its secret and issuer from the ignored `api/.env.clerk` file. The script refuses to overwrite an existing setup. Restart the API and rebuild the simulator app after setup. Production credentials and Apple signing capabilities require separate configuration.

Guests can browse jobs. Send the Clerk session token as `Authorization: Bearer <token>` for `GET /me`, `POST /match` and `POST /generate-resume`. The API returns 401 when authentication fails and 503 when verification is unconfigured. Native tokens may omit the origin. Configure trusted web origins explicitly with `CLERK_WEB_ORIGINS` (comma-separated) before enabling a web client.

The device keeps separate profiles, bookmarks and resume versions for each Clerk user. Existing data stays in guest mode. No account data is synced to PostgreSQL yet.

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

In database mode, the API syncs at startup and every 15 minutes while running. Each complete board snapshot runs inside a transaction. The board digest skips redundant content writes. Changed boards use an upsert keyed by `(source, board, external_id)`. A missing job becomes inactive and a new listing with the same provider key reactivates the original UUID. Failed or malformed snapshots retain the previous jobs. Failed or stale boards set the partial flag. A cold database without a successful sync returns HTTP 503. The database stores public job data and board status only.

Both tables use UUID primary keys. Jobs reference the unique source and board pair in `boards`. Use `jobs.id` for new internal references. The API continues to return `public_id` as `id` for bookmarks, saved resumes and pagination. The list excludes archived jobs. Details remain available by public ID with `isActive: false`.

`source_updated_at` retains provider ordering in milliseconds. `created_at` records insertion (migration time for pre-existing rows), `updated_at` tracks content and status changes, and `last_seen_at` tracks successful sightings. The trigram index requires `pg_trgm` in the `extensions` schema. Stop the old API before upgrading an existing deployment to migration 0001.

Run `npm test` with no database variables for unit tests. To include integration tests, set `TEST_DATABASE_URL` to an isolated local database named `rolestitch_test` on 127.0.0.1. Tests replace job data in that database.

## iOS and API endpoints

Open the shared `Teczka` scheme on an iOS simulator. All builds use the hosted API at `https://rolestitch-production.up.railway.app`. To point the app at another server, set the app's `RoleStitchJobsAPIURL` Info.plist key or set `ROLESTITCH_API_URL` in the Xcode scheme environment to an HTTPS base URL.

- `GET /jobs` returns 30 summaries by default. The response includes the filtered `total`, `partial` for unavailable boards, and `nextCursor` (null on the last page).
- For example, `GET /jobs?region=poland&specialty=Frontend&specialty=Backend&q=Warsaw&limit=20` searches titles, companies and locations. Regions are `all`, `poland` and `international`. Repeated specialty labels match any selected specialty. The limit accepts 1–100.
- Pass `nextCursor` as the URL-encoded `cursor` parameter with the same filters to continue. Start over after changing filters. Jobs sort by newest timestamp and then ID. Refresh from the start to see new or updated postings.
- `GET /jobs/{id}` returns the plain-text job description.
- `HOST` and `PORT` configure the server listener. The defaults bind to localhost on port 8787.

## Generate a resume from a career profile

Start Ollama locally with the `qwen3:8b` model available:

```sh
ollama serve
```

If the model is missing, run `ollama pull qwen3:8b` in another terminal. Set `OLLAMA_MODEL` when running the API to use another locally installed model that supports structured output.

`POST /generate-resume` accepts a live job ID and profile items containing an ID and text. Ollama returns relevant item IDs. RoleStitch validates them and builds a new JSON Resume document on the device from existing profile text. Separate contact fields are not sent to the server. Review the generated resume before saving it.

## Check a profile against a job

`POST /match` uses the same JSON input as resume generation. For example, replace the job ID with one from `GET /jobs`.

```json
{"jobID":"greenhouse:example:123","items":[{"id":"skills.0","text":"SwiftUI"}]}
```

The response contains up to six checks. Each has a verbatim `quote` from the whitespace-normalized posting and an `evidenceID` pointing to a submitted item, or an empty string for unsupported requirements. The API discards unknown IDs and unverified quotes. The client calculates the fraction of checks with evidence and omits the score when there are no checks.

The model sees the first 6,200 characters of the description and up to 60 profile excerpts totaling 9,600 UTF-16 code units. It can miss relevant evidence or misinterpret a requirement. The score only describes the selected checks. Match and resume requests share one local model slot and return HTTP 429 when busy.
