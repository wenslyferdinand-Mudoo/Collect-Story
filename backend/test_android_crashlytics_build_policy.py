"""Keep Crashlytics build identity present without automatic uploads."""
from pathlib import Path
import xml.etree.ElementTree as ET

ROOT = Path(__file__).resolve().parent.parent
ANDROID_NS = "{http://schemas.android.com/apk/res/android}"


def test_crashlytics_plugin_registered_and_applied():
    settings = (ROOT / "android/settings.gradle.kts").read_text()
    app = (ROOT / "android/app/build.gradle.kts").read_text()
    assert 'id("com.google.firebase.crashlytics") version "3.0.8" apply false' in settings
    assert 'id("com.google.firebase.crashlytics")' in app
    assert "buildTypes.configureEach" in app
    assert "mappingFileUploadEnabled = false" in app
    assert "nativeSymbolUploadEnabled = false" in app


def test_crashlytics_collects_only_with_consent_and_release_remains_minified():
    manifest = ET.parse(ROOT / "android/app/src/main/AndroidManifest.xml")
    collection = [
        node for node in manifest.findall("./application/meta-data")
        if node.get(ANDROID_NS + "name") == "firebase_crashlytics_collection_enabled"
    ]
    assert len(collection) == 1
    assert collection[0].get(ANDROID_NS + "value") == "false"
    app = (ROOT / "android/app/build.gradle.kts").read_text()
    release = app.split("buildTypes {", 1)[1].split('create("smoke")', 1)[0]
    assert "isMinifyEnabled = true" in release
    assert "isShrinkResources = true" in release
    assert "com.crashlytics.RequireBuildId" not in app
    assert "com.crashlytics.RequireBuildId" not in ET.tostring(
        manifest.getroot(), encoding="unicode"
    )
