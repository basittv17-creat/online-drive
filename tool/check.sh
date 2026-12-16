#!/usr/bin/env bash
set -euo pipefail
cd "$(dirname "$0")/.."
node --test functions/*.test.js
node --input-type=module --check < public/admin.js
node --check functions/index.js
node --check tool/access.js
node --check tool/emulator.js
node -e "require('./functions/engine').settings(require('./tool/config.example.json'))"
dart tool/check_fare.dart
dart analyze lib test tool/check_fare.dart
flutter test
python3 tool/test_platforms.py
firebase emulators:exec --project demo-online-drive --only auth,firestore,database 'GCLOUD_PROJECT=demo-online-drive node tool/emulator.js'
npm test --prefix tool
