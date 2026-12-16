"""Exercise native transformations on local SDK fixture text only."""
import os
from pathlib import Path
import plistlib
import runpy
import shutil
import tempfile
from unittest.mock import patch
import xml.etree.ElementTree as ET

templates = Path(os.environ["FLUTTER_ROOT"]) / "packages/flutter_tools/templates/app"
script = Path(__file__).with_name("platforms.py").resolve()

def fixture(args, check):
    project = Path(args[-1])
    files = {
      "android/app/src/main/AndroidManifest.xml": "android.tmpl/app/src/main/AndroidManifest.xml.tmpl",
      "android/app/build.gradle.kts": "android-kotlin.tmpl/app/build.gradle.kts.tmpl",
      "android/settings.gradle.kts": "android.tmpl/settings.gradle.kts.tmpl",
      "ios/Runner/Info.plist": "ios.tmpl/Runner/Info.plist.tmpl",
      "ios/Runner/AppDelegate.swift": "ios-swift.tmpl/Runner/AppDelegate.swift",
      "ios/Runner.xcodeproj/project.pbxproj": "ios-swift.tmpl/Runner.xcodeproj/project.pbxproj.tmpl",
    }
    (project/"android/app/src/debug").mkdir(parents=True)
    for dest,source in files.items():
        p=project/dest
        p.parent.mkdir(parents=True,exist_ok=True)
        p.write_text((templates/source).read_text().replace("{{projectName}}","online_drive"))

for configured in (False,True):
    with tempfile.TemporaryDirectory() as folder:
        root=Path(folder)
        (root/"tool").mkdir()
        copy=shutil.copy(script, root/"tool")
        stub=root/"fixture"
        stub.write_text("fixture")
        env=({k:str(stub) for k in ["ANDROID_FIREBASE_JSON","IOS_FIREBASE_PLIST","IOS_MAPS_KEY","ANDROID_MAPS_KEY"]}
             if configured else {})
        with patch.dict(os.environ,env,clear=True),patch("subprocess.run",side_effect=fixture):
            runpy.run_path(copy)
        manifest=ET.parse(root/"android/app/src/main/AndroidManifest.xml")
        assert len(manifest.findall("uses-permission"))==4
        assert bool(manifest.findall("application/meta-data[@{http://schemas.android.com/apk/res/android}name='com.google.android.geo.API_KEY']"))==configured
        info=plistlib.loads((root/"ios/Runner/Info.plist").read_bytes())
        assert ("DriveMapsKey" in info)==configured
        assert info["NSLocationWhenInUseUsageDescription"]
        assert ("GoogleService-Info.plist" in (root/"ios/Runner.xcodeproj/project.pbxproj").read_text())==configured
print("Native template checks passed with and without configuration")
