"""Validate the checked-in hosts and exercise both configuration paths offline."""
import json
import plistlib
import struct
import tempfile
from pathlib import Path
from xml.etree import ElementTree as ET
from platforms import ROOT, stage

android = ROOT / "android"
ios = ROOT / "ios"
for base in (android, ios):
    for f in base.rglob("*"):
        if not f.is_file() or f.suffix not in (".xml", ".plist", ".entitlements", ".storyboard",
                                                ".xcsettings", ".xcscheme", ".xcworkspacedata"):
            continue
        ET.parse(f)
for folder in ["mdpi","hdpi","xhdpi","xxhdpi","xxxhdpi"]:
    assert (android/f"app/src/main/res/mipmap-{folder}/ic_launcher.png").is_file()
manifest = ET.parse(android/"app/src/main/AndroidManifest.xml")
ns = "{http://schemas.android.com/apk/res/android}"
assert {p.get(ns+"name").split(".")[-1] for p in manifest.findall("uses-permission")} == {
    "INTERNET","ACCESS_FINE_LOCATION","ACCESS_COARSE_LOCATION","POST_NOTIFICATIONS"}
assert manifest.find("application").get(ns+"usesCleartextTraffic") is None
assert 'com.basittv17.online_drive' in (android/"app/build.gradle.kts").read_text()
plist = plistlib.loads((ios/"Runner/Info.plist").read_bytes())
assert plist["NSLocationWhenInUseUsageDescription"] and plist["UIBackgroundModes"] == ["remote-notification"]
assert plist["DriveMapsKey"] == "$(IOS_MAPS_KEY)"
project = (ios/"Runner.xcodeproj/project.pbxproj").read_text()
assert "com.basittv17.onlineDrive" in project and "{{" not in project
assert project.count("CODE_SIGN_ENTITLEMENTS = Runner/Runner.entitlements;") == 3
for catalog in (ios/"Runner/Assets.xcassets").glob("*/Contents.json"):
    for image in json.loads(catalog.read_text())["images"]:
        size = int(float(image.get("size","86").split("x")[0])*int(image["scale"][0]))
        png = (catalog.parent/image["filename"]).read_bytes()
        assert struct.unpack(">II", png[16:24]) == (size,size) and png[25] == 2
with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    for folder in ("android/app","ios/Runner","ios/Flutter"):
        (root/folder).mkdir(parents=True)
    assert stage(root,{}) == 0
    (root/"ios-client").write_bytes(plistlib.dumps({"BUNDLE_ID":"com.basittv17.onlineDrive"}))
    (root/"android-client").write_text(json.dumps({"client":[{"client_info":{"android_client_info":{
        "package_name":"com.basittv17.online_drive"}}}]}))
    env = {"IOS_FIREBASE_PLIST":root/"ios-client","ANDROID_FIREBASE_JSON":root/"android-client",
           "IOS_MAPS_KEY":"dummy-client-value"}
    assert stage(root,env) == stage(root,env) == 3
    try:
        stage(root,{**env, "IOS_MAPS_KEY":"different-fixture"})
        raise AssertionError("overwrote existing configuration")
    except FileExistsError:
        pass
    (root/"ios-client").write_bytes(plistlib.dumps({"BUNDLE_ID":"other.app"}))
    try:
        stage(root,env)
        raise AssertionError("accepted a mismatched client")
    except ValueError:
        pass
print("Native source, resources, foreground permissions and private configuration checks passed")
