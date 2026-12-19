"""Check the local RoleStitch archive before opening Organizer."""
import argparse
from pathlib import Path
import plistlib
import subprocess
import sys


def info(bundle):
    with (bundle / "Info.plist").open("rb") as stream:
        return plistlib.load(stream)


def check_archive(archive, signed):
    app = archive / "Products/Applications/Teczka.app"
    root = info(app)
    errors = []

    def check(condition, message):
        if not condition:
            errors.append(message)

    check(root["CFBundleIdentifier"] == "pl.teczka.app", "Unexpected app identifier")
    check((app / "PrivacyInfo.xcprivacy").is_file(), "Missing app privacy manifest")
    check(any("rolestitch" in item.get("CFBundleURLSchemes", [])
              for item in root.get("CFBundleURLTypes", [])), "Missing widget URL scheme")
    expected = {
        "pl.teczka.app.share": "com.apple.share-services",
        "pl.teczka.app.tracker": "com.apple.widgetkit-extension",
    }
    extensions = list((app / "PlugIns").glob("*.appex"))
    check(len(extensions) == len(expected), "Expected two app extensions")
    found = {}
    for bundle in [app, *extensions]:
        data = info(bundle)
        identifier = data["CFBundleIdentifier"]
        print(identifier, data["CFBundleShortVersionString"], "build", data["CFBundleVersion"])
        if bundle != app:
            found[identifier] = data["NSExtension"]["NSExtensionPointIdentifier"]
        for key in ["CFBundleVersion", "CFBundleShortVersionString", "MinimumOSVersion"]:
            check(data[key] == root[key], f"{identifier} has inconsistent {key}")
        check((bundle / data["CFBundleExecutable"]).is_file(), f"Missing executable in {identifier}")
        if signed:
            result = subprocess.run(["codesign", "--verify", "--strict", str(bundle)], capture_output=True)
            check(result.returncode == 0, f"Signature verification failed for {identifier}")
            result = subprocess.run(["codesign", "-d", "--entitlements", ":-", str(bundle)], capture_output=True)
            entitlements = plistlib.loads(result.stdout) if result.stdout else {}
            check("group.pl.teczka.app" in entitlements.get("com.apple.security.application-groups", []),
                  f"Missing App Group in {identifier}")
    check(found == expected, "Unexpected extension identifiers or extension points")
    if not root.get("RoleStitchClerkKey", "").startswith("pk_live_"):
        message = "Live Clerk publishable key missing. Check ROLESTITCH_CLERK_KEY before distribution."
        if signed:
            errors.append(message)
        else:
            print("Local build warning.", message)
    for error in errors:
        print(error, file=sys.stderr)
    return int(bool(errors))


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("archive", type=Path)
    parser.add_argument("--signed", action="store_true", help="Also check signatures, App Groups and live Clerk configuration")
    args = parser.parse_args()
    try:
        sys.exit(check_archive(args.archive, args.signed))
    except (OSError, KeyError, plistlib.InvalidFileException) as exc:
        sys.exit(f"Cannot inspect archive. {exc}")
