# RoleStitch

RoleStitch is a native iOS app for a job search. It gathers openings from public job boards, checks them against your career profile and builds a tailored resume for each application.

<p>
  <img src="AppStore/Screenshots/01-jobs.png" width="19%" alt="Job feed with region and role filters">
  <img src="AppStore/Screenshots/02-job-details.png" width="19%" alt="Job details with AI Match">
  <img src="AppStore/Screenshots/03-resume.png" width="19%" alt="My Resume with the career profile card">
  <img src="AppStore/Screenshots/04-fields.png" width="19%" alt="Onboarding: choosing fields">
  <img src="AppStore/Screenshots/05-preferences.png" width="19%" alt="Onboarding: job preferences">
</p>

## What it does

- **Jobs.** One feed from 29 public boards on Greenhouse, Lever, Ashby and SmartRecruiters, with filters for region, field, technology role, experience, work mode, date and company. Saved searches can send alerts.
- **For You.** Switch from Latest in Jobs to rank each batch of 30 results on device. Job titles are compared with your own profile headline, past roles, skills and saved titles. Saved companies also influence the order. The demo profile is ignored.
- **Insights.** Open the chart in Saved for current application stages and requirements without supporting evidence in saved AI matches for your current profile. Recurring topics count selected keywords once per posting across at least two saved jobs. Neither feature consumes AI credits.
- **Private jobs.** Tap + in Jobs or Saved to add an HTTPS bookmark or your own description. In Safari, use Share → RoleStitch and open the app to review the draft. The app never downloads the linked page. Add your own requirements to enable AI tools.
- **AI Match.** Compares your profile with a posting and shows which requirements it supports, each with a quote from the posting and the matching profile item.
- **Tailored resumes.** Selects the relevant parts of your career profile for a job, lets you edit the result and exports it as a PDF.
- **Application tracker.** Tracks the stage, notes, the resume you sent and interview reminders for every saved job.
- **Interview Prep.** Practice five standard questions for free or generate tailored questions. Review and edit your answers before choosing whether to send them for AI feedback. Leaving the practice screen clears the answers.
- **Resume Score.** A local checklist gives up to 100 points for profile completeness and shows how to fill in missing details. No AI request is made.
- **Company follows.** Follow a company from a public listing. Open Filters to see the saved search or use the bell to enable alerts.
- **Compare Saved Jobs.** With two or more saved jobs, compare location, work mode, experience, status and existing match scores.
- **Calendar and widget.** Open a saved application to add an interview through the system calendar editor. Enable widget counts in My Resume → Data & Privacy to show tracked application totals on the Home Screen. The setting applies to the device and follows the active account or guest.
- **Career profile.** Created by hand or imported from a PDF. Resumes are stored as [JSON Resume](https://jsonresume.org) documents.

Guests can browse jobs and practice standard questions. The AI tools need an account and have Free and Pro allowances.

## Architecture

```
Teczka/   SwiftUI app (iOS 26+)
Shared/   Local draft queue for the app and share extension
ShareExtension/   iOS share sheet
Tests/    iOS unit tests
api/      Node.js API (TypeScript)
```

**iOS app.** SwiftUI with an `@Observable` store. The career profile, saved jobs, notes, resume versions and AI matches are kept on the device, separately for each account. Cloud sync is optional. [Clerk](https://clerk.com) handles sign-in and StoreKit handles the Pro subscription.

**API.** A Node.js server that runs TypeScript directly. It syncs the job boards into PostgreSQL every 15 minutes, serves the paginated feed and verifies Clerk session tokens for the account and AI endpoints. The AI endpoints call Claude with structured outputs and count usage per account. The server returns only item IDs and quotes it can verify, and the app builds the resume on the device from your own text.

**Hosting.** The API runs on Railway and the database on Supabase. All app builds use the hosted API by default.

## Run it

Open `Teczka.xcodeproj` and run the shared `Teczka` scheme on an iOS 26+ simulator. The app talks to the hosted API, so no local server is needed. Product > Test runs the unit tests.

To work on the API:

```sh
npm --prefix api ci
npm --prefix api test
npm --prefix api start
```

It needs Node.js 22.18 or newer. Without a database it serves a temporary in-memory feed. See [api/README.md](api/README.md) for the endpoints, PostgreSQL, Clerk and AI setup, and [RELEASE.md](RELEASE.md) for the beta checklist.
