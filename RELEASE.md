# RoleStitch beta checklist

## Local validation

1. Use a disposable PostgreSQL database for tests. Set `TEST_DATABASE_URL` independently from the application database. Run `npm --prefix api run typecheck` and `npm --prefix api test`. Run the iOS unit tests with the shared `Teczka` scheme (Product > Test).
2. From `api`, check that `.env` points to local PostgreSQL. Run `node --env-file=.env src/migrate.ts` and `npm run start:local`. The regular migration script reads the hosted environment.
3. Open `Teczka.xcodeproj`. Use the shared `Teczka` scheme on an iOS 26+ simulator with the Debug launch argument `RoleStitchLocalAPI`. Release defaults to Railway.
4. Review onboarding, change filters, save a search and enable its bell. Verify alert delivery on a physical device with Background App Refresh enabled. Delivery time varies.
5. Use fictional profiles. Import a selectable PDF and check the text before sending. Save an AI match, create a tailored version and generate interview questions. Upload the cloud copy, restore it on another device and test a stale write. Verify that a different account cannot see the data.
6. Use the separate `RoleStitch StoreKit` scheme for simulated purchases. Local StoreKit transactions only exercise the purchase UI. The API still enforces Free limits.

## Signed beta

- Choose an Apple Developer team in Signing & Capabilities and verify the app record for `pl.teczka.app`. Increment the build number for each upload.
- Deploy the matching API and migrations through 0004 to the intended beta environment. Confirm Clerk issuer and backend secret match the iOS publishable key. Use `ROLESTITCH_CLERK_KEY` for a live publishable key. The default is the development instance.
- Before enabling hosted AI, set a spending budget and configure `ANTHROPIC_API_KEY` only on the server. Review privacy disclosures, support contact, account deletion and the privacy policy URL before distribution.
- Create the monthly subscription `pl.teczka.app.pro.monthly` in App Store Connect. Select the actual price there. The local StoreKit price is a fixture.
- Configure `APPLE_APP_ID` (numeric), `APPLE_ISSUER_ID`, `APPLE_KEY_ID` and `APPLE_PRIVATE_KEY` on the API. Use `APPLE_SANDBOX=1` on an isolated sandbox server. Production verification is the default. Keep private keys out of Xcode and Git.
- Verify purchase, restore, renewal, expiry, refund and account switching against the sandbox before enabling sales. Check limits through the API.
- Archive the shared `Teczka` scheme for a generic iOS device. Validate the signed archive in Organizer before uploading to App Store Connect. An unsigned build only checks compilation and packaging.

## Share extension

Sign both `pl.teczka.app` and `pl.teczka.app.share` with the same team. Enable the `group.pl.teczka.app` App Group on both identifiers. Test the Safari share sheet with a link, return to RoleStitch, review the draft and verify that it appears only in Saved. Deploy the API version supporting `privateJob` before using AI on these entries.

## Candidate tools

- In My Resume, open Resume Score before and after editing a fictional profile. Check that the sample profile earns no points and that unknown JSON Resume fields survive export.
- Save two jobs and compare them. Follow a public company, enable alerts explicitly and confirm that unfollowing preserves custom searches. Check For You with and without a personal profile.
- In Saved, check application stage counts. Use two saved matches with a shared unsupported topic, edit a relevant profile item and verify that stale results disappear.
- Open a saved application and use Add Interview to Calendar. Cancel and confirm no event was added. Save a separate test event on a test calendar and remove it afterward.
- Deploy the API version containing POST /interview-review before testing AI reviews. Practice five standard questions as a guest. With a test account, submit fictional answers after explicit confirmation and confirm that one successful batch uses one review. Test retry, monthly limits, and back navigation.
- Sign the app, share extension and widget (pl.teczka.app.tracker) with the same App Group. Try both widget sizes on a physical device. Enable counts under Data & Privacy, verify changes after tracking jobs, switch accounts, then turn counts off. Check that tapping the widget opens Saved. WidgetKit may defer refreshes.

## Archive checks

Build an unsigned archive for structural checks on a Mac with Xcode.

```sh
xcodebuild -project Teczka.xcodeproj -scheme Teczka -configuration Release \
  -destination 'generic/platform=iOS' -derivedDataPath DerivedData \
  -archivePath "$PWD/DerivedData/RoleStitch-local.xcarchive" CODE_SIGNING_ALLOWED=NO archive
python3 scripts/check-archive.py DerivedData/RoleStitch-local.xcarchive
```

For a signed distribution candidate, run the script with the signed archive path and `--signed` to check signatures, App Group entitlements and the live Clerk key prefix. Verify the matching Clerk backend and complete validation in Organizer before upload.
