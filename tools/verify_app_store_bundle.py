#!/usr/bin/env python3
"""Check the built app, not just project settings. Does not submit or validate with Apple servers."""

import argparse
import json
import plistlib
import re
import subprocess
from pathlib import Path


def check(condition, description):
    if not condition:
        raise SystemExit(f"FAIL: {description}")
    print(f"PASS: {description}")


def verify_offline_catalog(app):
    locations = [app, app / "Res", app / "Res/builtin"]

    def bundled(name):
        return next((folder / name for folder in locations if (folder / name).is_file()), None)

    path = bundled("OfflineCatalog.json")
    check(path is not None, "Offline catalog is included")
    catalog = json.loads(path.read_text())
    check(catalog["schema"] == 2 and catalog["revision"] == -1, "Offline catalog accepts online updates")
    for kind, key in [("character", "model"), ("dance", "clip")]:
        identifier = catalog["builtin"][kind]
        entries = catalog[kind + "s"]
        entry = next((item for item in entries if item["id"] == identifier), None)
        check(entry and entry.get("name") and entry.get(key), f"Offline {kind} is configured")
        asset = bundled(Path(entry[key]).name)
        check(asset and asset.stat().st_size > 0, f"Offline {kind} file is included")


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("bundle", type=Path, help="Path to Animo3D.app or its .xcarchive")
    args = parser.parse_args()
    app = args.bundle
    if app.suffix == ".xcarchive":
        app = app / "Products/Applications/Animo3D.app"
    info = plistlib.loads((app / "Info.plist").read_bytes())

    verify_offline_catalog(app)
    sdk = re.search(r"iphoneos(\d+)", info.get("DTSDKName", ""))
    check(sdk is not None and int(sdk.group(1)) >= 26, "iOS SDK meets Apple's published minimum of 26 (checked 2026-12-10)")
    check("iPhoneOS" in info.get("CFBundleSupportedPlatforms", []), "Built for iOS devices")
    minimum = tuple(map(int, info.get("MinimumOSVersion", "0").split(".")))
    check(minimum >= (13,), "Minimum deployment target meets Apple's published iOS 13 minimum")
    check(set(info.get("UIDeviceFamily", [])) == {1, 2}, "iPhone and iPad are supported")
    check(info.get("CFBundleIdentifier") == "com.animar.ar.companion.Animo3D", "Bundle identifier is correct")
    for key in [
        "FIREBASE_ANALYTICS_COLLECTION_ENABLED",
        "GOOGLE_ANALYTICS_DEFAULT_ALLOW_ANALYTICS_STORAGE",
        "GOOGLE_ANALYTICS_DEFAULT_ALLOW_AD_STORAGE",
        "GOOGLE_ANALYTICS_DEFAULT_ALLOW_AD_USER_DATA",
        "GOOGLE_ANALYTICS_DEFAULT_ALLOW_AD_PERSONALIZATION_SIGNALS",
        "GOOGLE_ANALYTICS_IDFV_COLLECTION_ENABLED",
    ]:
        check(info.get(key) is False, f"{key} is a Boolean false")

    check(bool(info.get("NSCameraUsageDescription")), "Camera purpose string is included")
    for language in ["en", "de", "es", "fr", "ja", "ko", "pt"]:
        folder = app / f"{language}.lproj"
        purposes = plistlib.loads((folder / "InfoPlist.strings").read_bytes())
        check(bool(purposes.get("NSCameraUsageDescription")), f"Camera purpose is localized in {language}")
        strings = plistlib.loads((folder / "Localizable.strings").read_bytes())
        check(bool(strings.get("Share Usage Analytics")), f"Analytics choice is localized in {language}")

    manifest = plistlib.loads((app / "PrivacyInfo.xcprivacy").read_bytes())
    check(manifest.get("NSPrivacyTracking") is False, "App privacy manifest declares no tracking")
    types = manifest.get("NSPrivacyCollectedDataTypes", [])
    expected = {"NSPrivacyCollectedDataType" + name for name in [
        "DeviceID", "ProductInteraction", "PurchaseHistory", "PerformanceData", "CoarseLocation"
    ]}
    check({item["NSPrivacyCollectedDataType"] for item in types} == expected, "Optional analytics data types are disclosed")
    check(all(item.get("NSPrivacyCollectedDataTypeTracking") is False for item in types), "Disclosed analytics types are not used for tracking")
    reasons = {item["NSPrivacyAccessedAPIType"] for item in manifest["NSPrivacyAccessedAPITypes"]}
    check(reasons == {"NSPrivacyAccessedAPICategory" + name for name in [
        "UserDefaults", "FileTimestamp", "SystemBootTime"
    ]}, "Required-reason API categories are included")
    for path in app.rglob("*.xcprivacy"):
        plistlib.loads(path.read_bytes())
    check(not list(app.rglob("*.storekit")), "Local StoreKit testing configurations are not shipped")
    check(not (app / ".artifacts").exists(), "Local development artifacts are not shipped")
    executable = app / info["CFBundleExecutable"]
    libraries = subprocess.check_output(["otool", "-L", str(executable)], text=True)
    check("AdSupport.framework" not in libraries, "App does not link the advertising identifier framework")
    check("GoogleAdsOnDeviceConversion" not in libraries, "App does not link on-device advertising conversion")
    signature = subprocess.run(
        ["codesign", "--verify", "--deep", "--strict", str(app)],
        capture_output=True,
        text=True,
    )
    check(signature.returncode == 0, f"Local code signature verification {signature.stderr.strip()}")
    print("NOT CHECKED: App Store Connect agreements, product availability, metadata, age rating, distribution signing and Apple's server-side validation/review.")


if __name__ == "__main__":
    main()
