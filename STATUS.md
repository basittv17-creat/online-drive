# Online Drive 1.0.0 · Source status

**Source scope complete (100%)** for the controlled prototype defined in the Urdu master command. This percentage counts implementation only. Live provider configuration, native compilation, device qualification, release and publication are separate and have no completion credit here.

Verified source snapshot on main through 1ed9d3222296dbd6679e595f426496636232ac24. All 100 tracked project files outside MASTER_COMMAND matched the local source by Git blob hash before this documentation update. The original master command, design HTML and historical archive remain unchanged. Start the next session by reading the latest main branch and Urdu command.

## Implemented scope

| Area | Source coverage |
|---|---|
| Android and iOS | Kotlin and Swift hosts, Gradle and Xcode projects, CocoaPods, launcher resources from the approved SVG, foreground location, push entitlement and optional client settings. Flutter 3.32.8 template attribution is in FLUTTER_LICENSE. |
| Entry and identity | Urdu and English Flutter screens, minimal role-specific registration, anonymous sign-in and saved installation identity. One role per installation. |
| Passenger | Permission fallback, manual pickup and destination pins, Maps adapter, vehicle selection, search, offers, rejection archive and reconnect. |
| Driver | Online presence, heartbeat expiry, disconnect handling, available requests, two route legs and total, fare entry, ignore, withdrawal, original-price acceptance or revised offer. |
| Booking | Server clock, city and vehicle eligibility, spatial shortlist, nearest ten per group, disjoint searches, configurable expiry, cooldowns and limits, integer cash amounts, single transactional reservation and retry guards. |
| Ride and chat | Arrival, travel, destination, direct cash completion, passenger acknowledgement, cancellation, history, complaints, private text, minimal FCM outbox and foreground refresh. Ended rides lose pins and messages. |
| Security and privacy | Authenticated callable, production App Check, pilot and admin claims, restrictive database rules, block and suspension checks, deletion queue, retention cleanup and bilingual public information pages. |
| Owner and costs | Restricted paginated owner console, complaint review log, area and search settings, daily route counter, request limits, structured operation metrics and monitoring links. |

## Source checks run

- Node 22 passed all 17 domain tests. Cases include concurrency, stale and withdrawn offers, driver filtering beyond 300 records, rejected groups, reconnect outcomes, revised price consent, duplicate chat and search protection, moderation paging, quotas and revocation.
- Dart analysis of lib, test and the cash checker reported no issues. All 24 standalone currency checks passed.
- Four headless Flutter tests passed with the standalone engine. These covered fare units, both registration modes, manual map selection, waiting on reconnect, revised fare approval and sending a participant message. Only a temporary test kernel was generated.
- The loopback HTTP integration suite passed against Auth, Firestore and Realtime Database emulators. It exercised token verification, rule denials, simultaneous accept requests, replayed notification events, duplicate chat, cancellation, reporting, blocking, disconnect and deletion. The Functions emulator's Unix socket was unavailable. The exported callable ran on local Express and the trigger handlers were invoked in process.
- A Chromium test with mocked provider transport passed access denial, escaped account names, moderation, review, configuration, sign-out and both public pages.
- Native source checks passed for XML, plists, bundle identifiers, entitlements, required permissions, icon dimensions and RGB encoding, absent client files, fixture client files, mismatched bundle rejection and overwrite protection. SDK wrapper staging and shell syntax checks passed. No Android or Apple application was compiled.

## External stages deferred by the owner

1. Supply separate authorized development and production Firebase projects, approved package registrations, Auth providers, restricted mobile client files, owner and pilot claims, App Check registrations, FCM and APNs credentials. Use README.md and tool/config.example.json. Local defaults require no real account.
2. Configure restricted Maps SDK keys and the server-only Routes secret after approval. Maps defaults to the marked simulation. Missing routes never produce invented distances. Real route usage, quotas, provider terms, regional settings and spending alerts need owner review.
3. Apply database rules, indexes, trigger and cleanup configuration and hosting only in an authorized environment. Verify live identity, notification delivery and provider behavior separately. No production city is enabled by default.
4. Native builds, mobile testing, network and load testing, public safety and legal review, signing and store publication remain separate. No APK, AAB, IPA, release build, deployment or billing activation was performed.
