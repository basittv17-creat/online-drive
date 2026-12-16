# Online Drive 1.0.0

International free ride booking platform. One anonymous installation selects one role. Drivers quote in local currency and passengers decide. Payment is cash directly between participants. The pilot has no payment service, commission, subscriptions or public access by default.

[Urdu requirements](MASTER_COMMAND/MASTER_COMMAND_URDU.md) · [Screen references](MASTER_COMMAND/APP_DESIGN_URDU.html) · [Source checks](STATUS.md)

## Local development

Use Flutter 3.32.8 with Dart 3.8.1, Python 3.10+, Node 22, JDK 21 and a compatible Firebase CLI. Point FLUTTER_ROOT at the SDK and CHROMIUM at your local Chromium binary for the isolated admin test. The toolchain can be installed independently of the repository.

```sh
npm ci --prefix functions
npm install --prefix tool
flutter pub get
bash tool/check.sh
```

The checks exercise the pricing functions, UI, domain rules, template transformations and Firebase emulators. They do not request an app package. The emulator suite accepts only the demo project and loopback endpoints. The test harness verifies anonymous tokens through the Auth emulator, exercises the exported callable over loopback HTTP using Express, checks Firestore and Realtime Database rules, and uses an in-process disconnect event and scheduled cleanup. The native template test runs on fixture copies.

For a disposable local API use `node functions/pilot.js`. It binds only to 127.0.0.1 port 8787 and resets when stopped. The mobile defaults are LOCAL=true, MAPS=false and HOST=127.0.0.1. The Android emulator host alias is 10.0.2.2. Use separate installations for each role. The sample cities exist only in the pilot adapter and test configuration. All offers require a driver action. The local protocol trusts the local caller, so never forward it or enter real personal information. The illustrated pin grid is marked as simulated. Unconfigured road distances are unavailable.

## Native source

Android and iOS application source, launcher assets, Xcode project, workspaces, CocoaPods setup and Gradle scripts are checked in. These hosts use Flutter 3.32.8 templates under FLUTTER_LICENSE. Identifiers are com.basittv17.online_drive and com.basittv17.onlineDrive pending owner confirmation.

Run `python3 tool/platforms.py` with FLUTTER_ROOT set to stage the SDK's local Gradle wrapper JAR. This step never regenerates project files. The script optionally validates and copies ANDROID_FIREBASE_JSON and IOS_FIREBASE_PLIST from private paths. Existing different files are preserved. Android applies Google services only with a local client file. CocoaPods attaches the iOS client resource during integration. For a credential-free local pilot omit both files.

Set IOS_MAPS_KEY when staging to write an ignored Private.xcconfig. Gradle reads ANDROID_MAPS_KEY from the local environment or private user Gradle properties. Restrict these keys by application identifier, certificate and SDK. Enable MAPS only when configured. Keep the Routes secret exclusively on the server. Use a separate checkout per environment and never stage generated credentials. The debug entitlement is for development APNs.

## Controlled Firebase configuration

- Keep development and production in separate approved projects. Select each by explicit project ID. Use separate client files and never commit credentials. The demo project is for emulator use. LOCAL=false with EMULATOR=true directs Auth and Functions to local ports 9099 and 5001 with the configured HOST. Production mode requires LOCAL=false and EMULATOR=false.
- Configure Anonymous Auth for testers and Google sign-in for the owner. Set up App Check on approved app registrations, including Play Integrity and Apple attestation, and enforce App Check for the database. Enable FCM delivery only with approved provider credentials, APNs setup, push capabilities and matching profiles. Notifications contain no fare, message text or coordinates. Foreground refresh remains independent.
- Firestore rules deny direct mobile and web data access. Deploy the supplied rules and indexes together only under separate deployment approval. The server uses transactions for ride ownership, quote version and profile reservation. Firestore stores only the latest driver fix alongside the reservation for atomic eligibility checks. Realtime Database holds a short connection identifier, with onDisconnect invalidation and heartbeat expiry. The disconnect trigger assumes the default database in the functions region. Align regions before provisioning.
- The owner page is /admin on Firebase Hosting. Set the public App Check site key in a deployment copy of public/appcheck.json. Hosting supplies /__/firebase/init.json. Authorized account management requires a verified Google owner with an admin custom claim. Individual anonymous testers require a pilot claim. A blocked pilot sees their UID for enrollment and can refresh after approval. A trusted operator can use `node tool/access.js PROJECT UID pilot grant` or substitute admin or revoke. The approved project must match APPROVED_PROJECT, and GOOGLE_APPLICATION_CREDENTIALS must reference an authorized private credential outside this repository. Never grant a claim from a user-supplied assertion. Refresh sign-in after changing access.
- Server configuration starts with no active cities. Review tool/config.example.json in the admin console. Enable only approved test regions. IDs must distinguish country and city. Radius is in km, ages in seconds, retention in days, and digits is the currency exponent. The service circle bounds both endpoints. Travel times are stored as server epoch milliseconds and history uses the device timezone. Daily limits reset on UTC boundaries.
- Routes is off by default. Only after separate owner approval for any associated services, bind ROUTES_KEY through Secret Manager, set ROUTES_ENABLED=true in the Functions deployment environment and configure an approved nonzero daily route cap. The callable requests two road legs on demand, validates the response and reuses the distance within the current invitation. Do not enable this adapter in a region where provider terms prohibit this use. Set provider quotas, usage monitoring and budget alerts separately. Alerts alone do not cap costs.
- Review the bilingual privacy and deletion pages before external use. Retention is configurable between 1 and 90 days. Trip pins and chat are cleared at closure. Online availability expires by heartbeat and a scheduled cleanup removes stale coordinates. Deletion immediately removes the profile and queues Auth deletion, shared history anonymization, and cleanup of associated reports and blocks. The scheduler is required for this work. Audit records expire after 90 days.

## Pilot boundaries

One session uses one role. Account recovery, verified public driver enrollment, emergency support, pickup OTP, jurisdiction clearance and final branding require separate owner decisions. The owner can page through accounts and complaints in groups of 100. Matching queries available drivers in the requested service area and vehicle class using a latitude band, then ranks by proximity before selecting at most ten new drivers per group. The band clears with driver presence. History shows the latest 50 trips. Refresh is foreground polling with FCM updates. Chat is limited to 150 text messages per ride. No service is provisioned, published or billed by these instructions alone.
