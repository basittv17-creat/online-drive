"""Stage optional private client inputs without regenerating native source."""
from pathlib import Path
import os
import json
import plistlib
import re
import shutil

ROOT = Path(__file__).resolve().parents[1]


def stage(root, env):
    files = {}
    if env.get("ANDROID_FIREBASE_JSON"):
        data = Path(env["ANDROID_FIREBASE_JSON"]).read_bytes()
        clients = json.loads(data)["client"]
        if not any(c["client_info"].get("android_client_info", {}).get("package_name")
                   == "com.basittv17.online_drive" for c in clients):
            raise ValueError("Android Firebase package mismatch")
        files["android/app/google-services.json"] = data
    if env.get("IOS_FIREBASE_PLIST"):
        data = Path(env["IOS_FIREBASE_PLIST"]).read_bytes()
        if plistlib.loads(data).get("BUNDLE_ID") != "com.basittv17.onlineDrive":
            raise ValueError("iOS Firebase bundle mismatch")
        files["ios/Runner/GoogleService-Info.plist"] = data
    if env.get("IOS_MAPS_KEY"):
        key = env["IOS_MAPS_KEY"]
        if not re.fullmatch("[A-Za-z0-9_-]{12,128}", key):
            raise ValueError("Invalid client key format")
        files["ios/Flutter/Private.xcconfig"] = f"IOS_MAPS_KEY = {key}\n".encode()
    for name, data in files.items():
        dest = root / name
        if dest.exists() and dest.read_bytes() != data:
            raise FileExistsError(f"Existing private file preserved: {name}")
    for name, data in files.items():
        dest = root / name
        if not dest.exists():
            with dest.open("xb") as output:
                dest.chmod(0o600)
                output.write(data)
    if env.get("FLUTTER_ROOT"):
        wrapper = "gradle/wrapper/gradle-wrapper.jar"
        source = Path(env["FLUTTER_ROOT"]) / "bin/cache/artifacts/gradle_wrapper" / wrapper
        dest = root / "android" / wrapper
        if source.is_file() and not dest.exists():
            shutil.copyfile(source, dest)
    return len(files)


if __name__ == "__main__":
    print(f"Validated {stage(ROOT, os.environ)} private client files.")
