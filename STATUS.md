# Online Drive 1.0.0 • Source status

The original Urdu command, design HTML and historical ZIP remain unchanged. Start future sessions from the latest main commit and read the Urdu command before editing.

| Area | Implementation and evidence |
|---|---|
| Registration | Shared Flutter screens, anonymous login adapter, Urdu and English, persisted identity, minimal form widget tests |
| Location | Permission fallback, manual grid and Google Maps pins, service circles, on-demand Routes integration, integer road-leg tests |
| Matching | City, vehicle, heartbeat, blocks, ten-driver groups, exclusions, expiry, daily caps |
| Fare and reconnect | Versioned consent, retained previous price, rejection, withdrawal, decline, timeout, new price and competing confirmations |
| Trip | Participant-only text, FCM outbox, arrival, departure, destination, cash completion, acknowledgement, cancellation and history |
| Privacy | Server-only data, scoped connection rules, reporting, blocking, suspension, deletion worker, retention, privacy and deletion pages |
| Owner | Role-gated dashboard, account management, city configuration, case review audit, counts, route usage, external console links |
| Platforms | Reproducible native source generator. Actual Android and iOS folders are generated locally and excluded from Git. |

## Checks run

- 13 Node tests passed. A separate loopback HTTP pilot scenario reached a confirmed ride.
- Dart analysis of lib, test and the cash checker reported no issues. 24 standalone currency checks passed.
- Three headless tests passed with the Flutter test engine, including both registration modes, manual pickup and destination selection and the cash unit test. The first run lacked the ink sparkle shader. The app uses the built-in ripple effect and the rerun passed.
- Auth, Firestore and Realtime Database emulators passed the integration scenario, including a concurrent acceptance race, direct access denials, reporting, blocking, disconnect handling, cancellation and identity cleanup. The full Functions emulator could not bind its Unix socket. The final harness served the exported callable through Express on loopback HTTP and validated anonymous tokens with Auth. Disconnect and scheduled cleanup events ran in process. App Check, FCM transport and cloud trigger delivery were not exercised.
- Android and iOS template transformations passed fixture checks with and without optional client settings. The native generator was not run end to end. The environment stopped Flutter version discovery on a metadata access attempt. Analysis and headless tests used the standalone Dart and test engine tools. Repeat server and emulator runs also passed on the declared Node 22 runtime.
- The owner web module passed syntax checking and an isolated Chromium test covering access denial, escaped account names, moderation, review, configuration, sign-out and the public pages. Live owner sign-in, provider credentials, live GPS, maps, routes and device notifications remain unverified. The production defaults keep pilot access restricted and no city active.

## Continuation

Verify platform generation on an approved Flutter host. Verify App Check enforcement, actual Functions trigger delivery, live owner authentication and restricted provider integrations in an authorized environment. Reassess polling, retention, candidate caps and region-specific requirements before wider use. Keep app packaging, mobile tests and publication separate. No release package, paid service activation or deployment has been performed.
