# ONLINE DRIVE — PROJECT MASTER COMMAND
Version: 1.0.0 | Specification revision: 1 | Status: initial development baseline
Repository: basittv17-creat/online-drive

## 0. Owner's mandatory coding-only instruction

Owner's mandatory coding-only instruction: follow the current Urdu master command at `MASTER_COMMAND/MASTER_COMMAND_URDU.md` and approved designs at `MASTER_COMMAND/APP_DESIGN_URDU.html`. Any ChatGPT chat, Work, Codex or authorized coding agent should independently use available Codex if needed, avoid unnecessary questions and intermediate approvals, continue feasible work despite blockers, and commit/push the complete specified source to main using authorized access (or authorized merge if required). No APK, AAB, IPA or other app package/release build or publication until all specified source coding is complete and verified on main. Source-level checks and unit/emulator tests are allowed. Report coding-only completion percentage, remaining items, actual checks and commits; do not claim 100% until source requirements are implemented and verified on main. Build, real-device testing and publishing are separate later phases with separate progress. If credentials, billing or required approvals are missing, use secure placeholders, mocks and setup instructions, finish unblocked code, disclose blockers; never enable billing without approval or bypass safeguards. Respect actual tool, permission and session limits and record continuation state. Do not change approved designs or business rules. The updated Urdu Markdown is authoritative; the original ZIP is a historical approved snapshot.

## 1. Owner requirements (binding for v1)
- One simple, international Android/iOS app, with Driver and Passenger modes. The platform owns no vehicles.
- App usage is free: no commission, subscriptions, paid features, ads requirement, wallet, in-app fare collection, payment gateway or online payment. Passenger pays agreed fare directly to driver in cash.
- Driver profile: name, home city, service city and vehicle type (bike, rickshaw, car, bus; expandable). Country may be inferred or selected as needed to disambiguate cities. No phone number, email, ID card, license, document uploads, bank account or profile photo required for the minimal prototype. No phone number shown to other users.
- Passenger profile: name and city only, with country context for international city identification. No unnecessary registration fields.
- Detect current GPS location on opening, subject to explicit OS permission; let passenger confirm or correct pickup and select destination on Google Maps. No tracking without permission.
- Passenger selects vehicle type and requests ride; nearby available drivers in the service area receive requests. Driver sees passenger name, pickup, destination, distance from driver to pickup, pickup-to-destination road distance and combined road distance. Driver sets their own fare.
- Passenger sees a group of up to approximately 10 offers; accept or reject each. Rejected offers stay accessible for this request. If offers are unsatisfactory, search the next nearby group without repeating already contacted drivers.
- Reconnect: passenger can request a previously rejected offer again. Driver receives a fresh request and may accept or decline; confirm at the previous quoted fare only if driver explicitly agrees and is still available. If declined or unavailable, passenger may continue with other offers. No unilateral booking. One accepted driver per ride.
- Upon confirmation notify both parties. Driver arrives, picks up passenger, drives to destination; passenger pays cash. Record completion, cancellation and history, never process money.
- Simple private in-app text chat between matched passenger and driver. No public phone number or direct contact display. No audio/video calls or attachments in v1.
- Public GitHub source repository, private production database and credentials. Develop with owner + ChatGPT; no software company required for prototype.

## 2. Proposed technical decisions (owner may revise)
- Flutter/Dart shared mobile application; Firebase anonymous authentication for prototype (persistent UID; account recovery not guaranteed after reinstall or device change); Firestore for profiles/rides/offers/messages, Realtime Database for short-lived online driver coordinates, FCM for targeted push, Cloud Functions for trusted backend actions.
- Google Maps SDK, Google Routes API for road distances, optional Places API or map pin selection for destination. Use GPS/geohash straight-line proximity only to shortlist drivers, never label it as road distance. Compute actual road distance for candidate drivers when required; reuse passenger trip distance within a request only as allowed by provider terms. No repeated API call on every GPS update. Limit candidates, rate-limit requests, set API quotas and budget alerts. Budget alerts are not a hard spending cap.
- No paid custom domain required; Firebase Hosting default subdomain for privacy policy, deletion page and minimal admin console if needed.
- Proposed search radius sequence 2, 5, 10 km; configurable, not fixed owner policy. At most ten active offers per group, no fabricated offers when fewer drivers respond. Timeout, retry interval, maximum rounds and reconnect limits configurable; exact values to be approved.
- International-ready country/city IDs, local currency ISO code, integer minor-unit amounts, local formats, localization (initial languages to be approved), timezone-aware UTC timestamps. No cross-currency offers for a single ride. Bus initially means whole-vehicle ride; scheduled seat booking excluded unless owner later approves.
- Minimal admin tools: disable/report/block accounts, inspect authorized ride metadata, manage cities/configuration, handle safety reports; role-based audited access, no unrestricted location/ chat browsing.
- Account deletion, privacy notice, report/block, rate limiting and basic safety controls must be implemented. Optional pickup OTP and emergency support design to be approved before launch.

## 3. Screen inventory
Welcome / mode selection; first-time driver or passenger setup; location permission; passenger pickup and destination map; vehicle selection; search/loading; active offers; rejected offers/reconnect; confirmed ride and live status; text chat; ride history; settings/account deletion/report. Driver dashboard with online/offline, incoming requests, fare entry, sent offers/reconnect, active ride, completion and history. Admin console separate and access-controlled.

## 4. Backend state and concurrency
- Ride: searching -> confirmed -> arrived -> in_progress -> completed; cancellation/expiry transitions defined and validated server-side.
- Offer: pending/active -> rejected, accepted, expired or cancelled; rejected -> reconnect_pending -> accepted or declined/expired. A driver can withdraw an unaccepted offer. Reconnect acceptance must atomically confirm ride if still eligible; changed fare requires fresh passenger consent.
- Use trusted transactions to reserve one driver and one passenger, enforce one active confirmed ride each, check latest driver availability, offer validity, currency and auth UID. Competing accepts/reconnects must not double book. Cancel all other active offers/requests on successful confirmation. Duplicate notifications and retry calls must be idempotent. On cancel/complete release driver availability safely.
- Driver online status requires fresh heartbeat; stale/offline/busy drivers excluded. Notifications contain minimal information and fetch sensitive ride details only after authorization. Do not send exact pickup coordinates to unrelated users or expose driver location publicly. Nearby eligible drivers may see necessary request details for quoting; revoke on expiry/rejection unless reconnect authorized.
- Chat authorized only for confirmed ride participants, limited text length and rate, report/block and retention/deletion policy. Prevent obvious phone/contact sharing if feasible; no guarantee a filter catches all obfuscation.
- Suggested data entities: users, driverAvailability, rideRequests, offers, rides, messages, reports, appConfig. Use server timestamps and scoped queries; exact schema and indexes to be documented before implementation.
- Default deny Firebase rules; role/ownership checks; App Check as appropriate; server-side validations and emulators. Do not trust client status, fare, or driver eligibility. Restrict mobile API keys by platform and API; keep server credentials in managed secrets. Never commit tokens, service account JSON, user data or unrestricted server keys.

## 5. Privacy, safety and launch gate
Minimal registration is the owner's prototype requirement, NOT approval for unverified public commercial ride operation. No real public ride matching until applicable transport licensing, driver/vehicle eligibility and verification, insurance, privacy, safety and store requirements have been checked and satisfied for each launch jurisdiction. If required, add separate verification with minimal necessary data before enabling real service. Use simulated or controlled consenting testers during prototype. No unrestricted continuous tracking: passenger pickup only when needed, driver online/active ride only with consent and OS permission, revoke access at ride end. Document retention and deletion; no unnecessary location trails. Do not claim global legal readiness or guaranteed user safety.
 
## 6. Cost controls
No fixed annual Firebase fee assumed. Free tiers for development; Blaze/Maps billing may be required for live integration. Use emulators and mock routes first. Monitor reads/writes, storage, network, Functions, notifications and route/places calls. Configure quotas, app-side and server-side throttles, maximum search fan-out and billing alerts. Paid expansion only with owner approval; never promise millions of active users at fixed minimal cost.

## 7. Development order
1. Repository and this specification.
2. Flutter scaffold, Android/iOS identifiers (confirm permanent unique IDs before release), gitignore, README and basic CI.
3. Welcome, registration and dashboards with mock data.
4. Firebase projects for development and production, auth, schema, security rules, emulator tests.
5. GPS permissions, map and destination, route calculation.
6. Driver availability, geographic matching, offers, next batch, rejection and reconnect; transaction and concurrency tests.
7. Push notifications, confirmed ride status, cash-only completion, chat.
8. Admin, privacy, reporting, deletion, safety and cost controls.
9. Device testing, offline/network failures, app lifecycle, permission denied, abuse tests and cost/load tests.
10. Legal/security/store review and authorized pilot, then staged expansion. Android and iOS builds require appropriate toolchains; iOS signing/build requires macOS/Xcode or compatible cloud service.

## 8. Acceptance tests
- Both modes register with only specified fields; no phone display or payment features.
- Denied GPS handled gracefully; pickup can be corrected; route distance correctly separates pickup leg and trip leg.
- Only eligible nearby online drivers receive request; offers display correct currency and distance.
- Ten offers can be rejected; next batch excludes previously contacted drivers; rejected offer reconnect supports accept, decline, expiry and unavailable driver.
- Simultaneous accept/reconnect yields exactly one confirmed ride; no duplicate driver assignments.
- Only participants can chat; unrelated accounts cannot read private coordinates or messages.
- Cancellation and completion correctly clear availability and access; cash fare shown as agreed, no funds handled.
- Security rules, notifications, account deletion, budget limits and device behavior tested before release.

## 9. Working protocol
Read this file and current code before each development session. Owner requirements take precedence over proposed implementation choices. Do not silently change scope, add paid services, enable live billing, publish an app or make unrelated changes. Record approved changes here with a revision note. Implement in small reviewable commits, run available tests and report actual results and blockers. Never claim tests or deployments not performed. Maintain a project status log as implementation begins.

## 10. Current status
Repository created. Master specification added. No Flutter source code, Firebase project, map credentials, store account setup, production deployment or verified launch approval is implied by this file. Name Online Drive is provisional pending trademark/store clearance. Next: create Flutter project scaffold after checking owner's development environment.
