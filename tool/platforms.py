"""Generate native source from the installed Flutter SDK, without compiling."""
import os
import plistlib
import re
import shutil
import subprocess
import tempfile
from pathlib import Path
from xml.sax.saxutils import escape

root = Path(__file__).resolve().parents[1]
org = "com.basittv17"
android = root / "android"
ios = root / "ios"
if android.exists() or ios.exists():
    raise SystemExit("Existing platform folders preserved. Run in a clean checkout.")

with tempfile.TemporaryDirectory() as tmp:
    app = Path(tmp) / "online_drive"
    subprocess.run(["flutter", "create", "--no-pub", "--org", org,
                    "--platforms=android,ios", str(app)], check=True)
    manifest = app / "android/app/src/main/AndroidManifest.xml"
    text = manifest.read_text().replace('android:label="online_drive"', 'android:label="Online Drive"')
    permissions = ["INTERNET", "ACCESS_COARSE_LOCATION", "ACCESS_FINE_LOCATION", "POST_NOTIFICATIONS"]
    text = text.replace("<application", "".join(
        f'<uses-permission android:name="android.permission.{k}"/>\n    ' for k in permissions) + "<application", 1)
    key = os.getenv("ANDROID_MAPS_KEY")
    if key:
        text = text.replace("</application>", '<meta-data android:name="com.google.android.geo.API_KEY" android:value="' +
                            escape(key) + '"/>\n    </application>')
    manifest.write_text(text)
    debug = app / "android/app/src/debug/AndroidManifest.xml"
    debug.write_text('<manifest xmlns:android="http://schemas.android.com/apk/res/android">'
                     '<uses-permission android:name="android.permission.INTERNET"/>'
                     '<application android:usesCleartextTraffic="true"/></manifest>')
    gradle = app / "android/app/build.gradle.kts"
    gradle.write_text(re.sub(r'minSdk = .*', 'minSdk = maxOf(23, flutter.minSdkVersion)', gradle.read_text()))
    if os.getenv("ANDROID_FIREBASE_JSON"):
        shutil.copyfile(os.environ["ANDROID_FIREBASE_JSON"], gradle.parent / "google-services.json")
        for file, suffix in [(app / "android/settings.gradle.kts", ' version "4.4.2" apply false'), (gradle, '')]:
            file.write_text(file.read_text().replace('plugins {','plugins {\n    id("com.google.gms.google-services")'+suffix,1))
    runner = app / "ios/Runner"
    path = runner / "Info.plist"
    info = plistlib.loads(path.read_bytes())
    info.update(CFBundleDisplayName="Online Drive",
                NSLocationWhenInUseUsageDescription="Select your pickup or share your position during driver availability.",
                UIBackgroundModes=["remote-notification"])
    if os.getenv("IOS_MAPS_KEY"):
        info["DriveMapsKey"] = os.environ["IOS_MAPS_KEY"]
        delegate = runner / "AppDelegate.swift"
        swift = delegate.read_text()
        swift, count = re.subn(r'(-> Bool\s*\{)', r'\1\n    GMSServices.provideAPIKey(Bundle.main.object(forInfoDictionaryKey: "DriveMapsKey") as! String)', swift, count=1)
        if count != 1:
            raise SystemExit("Unsupported Flutter AppDelegate template")
        delegate.write_text("import GoogleMaps\n" + swift)
    path.write_bytes(plistlib.dumps(info))
    if os.getenv("IOS_FIREBASE_PLIST"):
        shutil.copyfile(os.environ["IOS_FIREBASE_PLIST"], runner / "GoogleService-Info.plist")
    project = app / "ios/Runner.xcodeproj/project.pbxproj"
    if os.getenv("IOS_FIREBASE_PLIST"):
        content = project.read_text()
        entries = {
            "/* Begin PBXBuildFile section */": 'A42DF00C0000000000000001 = {isa = PBXBuildFile; fileRef = A42DF00C0000000000000002; };',
            "/* Begin PBXFileReference section */": 'A42DF00C0000000000000002 = {isa = PBXFileReference; lastKnownFileType = text.plist.xml; path = "GoogleService-Info.plist"; sourceTree = "<group>"; };',
            "97C147021CF9000F007C117D /* Info.plist */,": "A42DF00C0000000000000002,",
            "3B3967161E833CAA004F5970 /* AppFrameworkInfo.plist in Resources */,": "A42DF00C0000000000000001,",
        }
        for anchor, value in entries.items():
            if content.count(anchor) != 1:
                raise SystemExit("Unsupported Xcode template, use Flutter 3.32.8")
            content = content.replace(anchor, anchor + "\n\t\t\t\t" + value)
        (runner / "Runner.entitlements").write_bytes(plistlib.dumps({"aps-environment": "development"}))
        content = content.replace("INFOPLIST_FILE = Runner/Info.plist;",
            "INFOPLIST_FILE = Runner/Info.plist;\n\t\t\t\tCODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;")
        project.write_text(content)
    project.write_text(re.sub(r'IPHONEOS_DEPLOYMENT_TARGET = [0-9.]+;', 'IPHONEOS_DEPLOYMENT_TARGET = 15.0;', project.read_text()))
    for target in (android, ios):
        shutil.copytree(app / target.name, target)
