"""Build a local device archive. Optional IPA consumers must explicitly opt in."""
import argparse
import base64
import datetime as dt
import hashlib
import json
import os
from pathlib import Path
import plistlib
import re
import secrets
import shutil
import subprocess
import sys
import tempfile
import zipfile

DEFAULT_BUNDLE_ID = "com.sorarararaararaarra19.hour"
WIDGET_GROUP = "group.com.sorarararaararaarra19.hour"
CLOUD_CONTAINER = "iCloud." + DEFAULT_BUNDLE_ID


def validate_cloud_entitlements(entitlements, *, profile=False, widget=False):
    """Require the exact app capability; never grant CloudKit to the widget."""
    prefix = "com.apple.developer.icloud-"
    if widget:
        if any(key.startswith(prefix) for key in entitlements):
            raise ValueError("Widget must retain App Group-only access without iCloud")
        return
    if entitlements.get(prefix + "container-identifiers") != [CLOUD_CONTAINER]:
        raise ValueError("Main app must authorize exactly the Hour iCloud container")
    services = entitlements.get(prefix + "services")
    if services != ["CloudKit"] and not (profile and (services == "*" or services == ["*"])):
        raise ValueError("Main app must authorize CloudKit (wildcard allowed only in Apple profile)")
    environment = entitlements.get(prefix + "container-environment")
    if (profile and "Production" not in ([environment] if isinstance(environment, str) else environment or [])) or (not profile and environment != "Production"):
        raise ValueError("Distribution signing must authorize the Production iCloud environment")


def verify_signed_cloud(app, env):
    """Inspect the actual signatures after archive/export, without logging contents."""
    for target, widget in [(app, False), (app / "PlugIns/HourWidgets.appex", True)]:
        raw = command(["codesign", "-d", "--entitlements", ":-", str(target)], env, private=True)
        validate_cloud_entitlements(plistlib.loads(raw.encode()), widget=widget)
        decoded = command(["security", "cms", "-D", "-i", str(target / "embedded.mobileprovision")], env, private=True)
        validate_cloud_entitlements(plistlib.loads(decoded.encode())["Entitlements"], profile=True, widget=widget)


def validate_profile(profile, team_id, bundle_id, now=None, app_group=None):
    """Check decoded, signed profile content before installing it on the runner."""
    now = now or dt.datetime.now(dt.timezone.utc)
    if not re.fullmatch(r"[A-Z0-9]{10}", team_id):
        raise ValueError("HOUR_TEAM_ID must be the 10-character Apple Team ID")
    if not re.fullmatch(r"[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+", bundle_id):
        raise ValueError("HOUR_BUNDLE_ID must be an explicit reverse-DNS bundle ID")
    if team_id not in profile.get("TeamIdentifier", []):
        raise ValueError("Provisioning profile belongs to a different Apple team")
    entitlements = profile.get("Entitlements", {})
    identifier = entitlements.get("application-identifier", "")
    if identifier.partition(".")[2] != bundle_id:
        raise ValueError("Provisioning profile does not match the explicit bundle ID")
    if app_group and app_group not in entitlements.get("com.apple.security.application-groups", []):
        raise ValueError(f"Provisioning profile for {bundle_id} must authorize the Hour widget App Group")
    if entitlements.get("get-task-allow", False):
        raise ValueError("A development profile cannot be used for App Store Connect")
    if "ProvisionedDevices" in profile or profile.get("ProvisionsAllDevices", False):
        raise ValueError("Use an App Store Connect profile, not Ad Hoc or Enterprise")
    if "iOS" not in profile.get("Platform", []):
        raise ValueError("Provisioning profile is not for iOS")
    expiry = profile.get("ExpirationDate")
    if not isinstance(expiry, dt.datetime):
        raise ValueError("Provisioning profile has no valid expiration date")
    if expiry.tzinfo is None:
        expiry = expiry.replace(tzinfo=dt.timezone.utc)
    if expiry <= now:
        raise ValueError("Provisioning profile has expired")
    uuid = profile.get("UUID", "")
    if not re.fullmatch(r"[A-Fa-f0-9-]{36}", uuid):
        raise ValueError("Provisioning profile UUID is invalid")
    if not profile.get("DeveloperCertificates"):
        raise ValueError("Provisioning profile contains no signing certificate")
    return uuid


def command(args, env, log=None, private=False):
    # Never print argument lists: security import receives a password argument.
    if log and not private:
        with log.open("w", encoding="utf-8") as output:
            process = subprocess.Popen(args, env=env, stdout=subprocess.PIPE,
                                       stderr=subprocess.STDOUT, text=True)
            for line in process.stdout:
                output.write(line)
                print(line, end="", flush=True)
            status = process.wait()
        if status:
            raise RuntimeError(f"{Path(args[0]).name} failed (exit {status}); see {log}")
        return ""
    result = subprocess.run(args, env=env, stdout=subprocess.PIPE,
                            stderr=subprocess.PIPE, text=True)
    if result.returncode:
        if not private:
            print(result.stdout, end="")
            print(result.stderr, end="", file=sys.stderr)
        raise RuntimeError(f"{Path(args[0]).name} failed (exit {result.returncode})")
    return result.stdout


def select_xcode(env):
    candidates = []
    for app in Path("/Applications").glob("Xcode*.app"):
        match = re.fullmatch(r"Xcode_(\d+(?:\.\d+)*)\.app", app.name)
        if match:
            version = tuple(map(int, match.group(1).split(".")))
            developer = app / "Contents/Developer"
            if version >= (26,) and developer.is_dir():
                candidates.append((version, str(developer.resolve())))
    if not candidates:
        raise RuntimeError("No installed stable Xcode 26 or later; no runtime or Xcode is downloaded automatically")
    env["DEVELOPER_DIR"] = max(candidates)[1]
    version = command(["xcodebuild", "-version"], env).strip()
    sdk = command(["xcrun", "--sdk", "iphoneos", "--show-sdk-version"], env).strip()
    if int(sdk.split(".")[0]) < 26:
        raise RuntimeError("The selected Xcode does not provide an iOS 26 or later device SDK")
    return version, sdk


def required(name, values):
    value = values.get(name, "")
    if not value:
        raise ValueError(f"Missing {name}; configure it in GitHub Actions settings")
    return value


def build(mode, export_consumer=None):
    if export_consumer is not None and mode != "signed":
        raise ValueError("An exported IPA consumer requires signed mode")
    if sys.platform != "darwin" or os.environ.get("GITHUB_ACTIONS") != "true":
        raise RuntimeError("Run this build script only on a GitHub-hosted macOS runner")
    # Remove secrets from the environment inherited by xcodebuild and other tools.
    credentials = {name: os.environ.pop(name, "") for name in (
        "HOUR_CERTIFICATE_P12_BASE64", "HOUR_P12_PASSWORD", "HOUR_APPSTORE_PROFILE_BASE64",
        "HOUR_WIDGET_APPSTORE_PROFILE_BASE64")}
    env = dict(os.environ)
    evidence = Path("artifacts") / f"device-{mode}"
    evidence.mkdir(parents=True, exist_ok=True)
    version, sdk = select_xcode(env)
    bundle_id = env.get("HOUR_BUNDLE_ID") or DEFAULT_BUNDLE_ID
    if not re.fullmatch(r"[A-Za-z0-9-]+(?:\.[A-Za-z0-9-]+)+", bundle_id):
        raise ValueError("Invalid HOUR_BUNDLE_ID")
    run_number = int(env.get("GITHUB_RUN_NUMBER", "1"))
    attempt = int(env.get("GITHUB_RUN_ATTEMPT", "1"))
    if not 1 <= run_number <= 9999 or not 1 <= attempt <= 99:
        raise ValueError("Build number is outside Apple's CFBundleVersion component limits")
    build_number = f"{run_number}.{attempt}"
    environment = {"commit": env["GITHUB_SHA"], "xcode": version, "sdk": sdk,
                   "developerDirectory": env["DEVELOPER_DIR"], "bundleID": bundle_id,
                   "buildNumber": build_number, "mode": mode, "uploaded": False}
    (evidence / "environment.json").write_text(json.dumps(environment, indent=2) + "\n")
    print(json.dumps(environment, indent=2), flush=True)
    installed_profiles = []
    keychain = None
    with tempfile.TemporaryDirectory(prefix="hour-device-", dir=env["RUNNER_TEMP"]) as directory:
        work = Path(directory)
        archive = work / "Hour.xcarchive"
        signing = ["CODE_SIGNING_ALLOWED=NO", "CODE_SIGNING_REQUIRED=NO", "CODE_SIGN_IDENTITY="]
        identity = team_id = None
        profiles = {}
        try:
            if mode == "signed":
                team_id = required("HOUR_TEAM_ID", env)
                bundle_id = required("HOUR_BUNDLE_ID", env)
                p12 = work / "distribution.p12"
                p12.write_bytes(base64.b64decode(required("HOUR_CERTIFICATE_P12_BASE64", credentials), validate=True))
                p12.chmod(0o600)
                permitted_signers = []
                for app_id, secret in [(bundle_id, "HOUR_APPSTORE_PROFILE_BASE64"),
                                       (bundle_id + ".widgets", "HOUR_WIDGET_APPSTORE_PROFILE_BASE64")]:
                    profile_file = work / (app_id + ".mobileprovision")
                    profile_file.write_bytes(base64.b64decode(required(secret, credentials), validate=True))
                    profile_file.chmod(0o600)
                    decoded = command(["security", "cms", "-D", "-i", str(profile_file)], env, private=True)
                    profile = plistlib.loads(decoded.encode())
                    profile_id = validate_profile(profile, team_id, app_id, app_group=WIDGET_GROUP)
                    validate_cloud_entitlements(profile["Entitlements"], profile=True,
                                                widget=app_id.endswith(".widgets"))
                    profiles[app_id] = profile_id
                    permitted_signers.append({hashlib.sha1(cert).hexdigest().upper() for cert in profile["DeveloperCertificates"]})
                    for relative in ["Library/MobileDevice/Provisioning Profiles",
                                     "Library/Developer/Xcode/UserData/Provisioning Profiles"]:
                        folder = Path.home() / relative
                        folder.mkdir(parents=True, exist_ok=True)
                        destination = folder / f"{profile_id}.mobileprovision"
                        if destination.exists():
                            raise ValueError("Runner already contains this provisioning profile; it will not be overwritten")
                        shutil.copyfile(profile_file, destination)
                        destination.chmod(0o600)
                        installed_profiles.append(destination)
                keychain = work / "hour-signing.keychain-db"
                password = secrets.token_urlsafe(32)
                command(["security", "create-keychain", "-p", password, str(keychain)], env, private=True)
                command(["security", "set-keychain-settings", "-lut", "21600", str(keychain)], env, private=True)
                command(["security", "unlock-keychain", "-p", password, str(keychain)], env, private=True)
                command(["security", "import", str(p12), "-P", required("HOUR_P12_PASSWORD", credentials),
                         "-A", "-t", "cert", "-f", "pkcs12", "-k", str(keychain)], env, private=True)
                command(["security", "set-key-partition-list", "-S", "apple-tool:,apple:,codesign:",
                         "-k", password, str(keychain)], env, private=True)
                command(["security", "list-keychains", "-d", "user", "-s", str(keychain)], env, private=True)
                identities = command(["security", "find-identity", "-v", "-p", "codesigning", str(keychain)], env, private=True)
                fingerprints = re.findall(r"\b([0-9A-F]{40})\b", identities)
                allowed = set.intersection(*permitted_signers)
                identity = next((item for item in fingerprints if item in allowed), None)
                if not identity:
                    raise ValueError("No valid signing identity matches the certificate in the provisioning profile")
                signing = ["CODE_SIGN_STYLE=Manual", f"DEVELOPMENT_TEAM={team_id}",
                           f"CODE_SIGN_IDENTITY={identity}", f"HOUR_APP_PROFILE={profiles[bundle_id]}",
                           f"HOUR_WIDGET_PROFILE={profiles[bundle_id + '.widgets']}"]
            command(["xcodebuild", "-project", "ios/Hour.xcodeproj", "-scheme", "Hour",
                     "-configuration", "Release", "-destination", "generic/platform=iOS",
                     "-derivedDataPath", str(work / "DerivedData"), "-archivePath", str(archive),
                     f"HOUR_APP_BUNDLE_ID={bundle_id}", f"CURRENT_PROJECT_VERSION={build_number}",
                     *signing, "archive"], env, log=evidence / "archive.log")
            app = archive / "Products/Applications/Hour.app"
            with (app / "Info.plist").open("rb") as source:
                info = plistlib.load(source)
            with (app / "PlugIns/HourWidgets.appex/Info.plist").open("rb") as source:
                widget = plistlib.load(source)
            if (widget.get("CFBundleIdentifier") != bundle_id + ".widgets"
                    or widget.get("CFBundleVersion") != info.get("CFBundleVersion")):
                raise ValueError("The embedded widget has an unexpected bundle ID or build number")
            architecture = command(["xcrun", "lipo", "-archs", str(app / info["CFBundleExecutable"])], env).strip()
            if info.get("CFBundleIdentifier") != bundle_id or "arm64" not in architecture.split():
                raise ValueError("Archive has an unexpected bundle ID or device architecture")
            if info.get("MinimumOSVersion") != "17.0":
                raise ValueError("The iOS 17.0 minimum deployment target changed unexpectedly")
            if not info.get("DTSDKName", "").startswith("iphoneos"):
                raise ValueError("Archive was not built with a physical-device iOS SDK")
            result = {**environment, "archiveBuilt": True, "architecture": architecture,
                      "minimumOSVersion": info["MinimumOSVersion"], "archiveSDK": info["DTSDKName"],
                      "signatureVerified": False, "ipaExported": False}
            if mode == "signed":
                command(["codesign", "--verify", "--deep", "--strict", "--verbose=2", str(app)], env,
                        log=evidence / "signature-verification.log")
                verify_signed_cloud(app, env)
                options = {"method": "app-store-connect", "destination": "export", "signingStyle": "manual",
                           "teamID": team_id, "signingCertificate": identity,
                           "provisioningProfiles": profiles, "manageAppVersionAndBuildNumber": False,
                           "iCloudContainerEnvironment": "Production"}
                export_options = work / "ExportOptions.plist"
                export_options.write_bytes(plistlib.dumps(options))
                command(["xcodebuild", "-exportArchive", "-archivePath", str(archive),
                         "-exportOptionsPlist", str(export_options), "-exportPath", str(work / "export")],
                        env, log=evidence / "export.log")
                ipas = list((work / "export").glob("*.ipa"))
                if len(ipas) != 1:
                    raise ValueError("Expected exactly one exported IPA")
                with zipfile.ZipFile(ipas[0]) as ipa:
                    required_profiles = {"Payload/Hour.app/embedded.mobileprovision",
                                         "Payload/Hour.app/PlugIns/HourWidgets.appex/embedded.mobileprovision"}
                    if ipa.testzip() is not None or not required_profiles.issubset(ipa.namelist()):
                        raise ValueError("Exported IPA is invalid or missing an application or widget provisioning profile")
                    exported = work / "verified-export"
                    ipa.extractall(exported)
                exported_app = exported / "Payload/Hour.app"
                command(["codesign", "--verify", "--deep", "--strict", str(exported_app)], env, private=True)
                verify_signed_cloud(exported_app, env)
                result.update(signatureVerified=True, ipaExported=True,
                              cloudEntitlementsVerified=True, cloudEnvironment="Production",
                              cloudContainer=CLOUD_CONTAINER, widgetCloudAccess=False)
            (evidence / "archive-summary.json").write_text(json.dumps(result, indent=2) + "\n")
            print(json.dumps(result, indent=2), flush=True)
            if export_consumer is not None:
                export_consumer(ipas[0], result, env)
            # No archive, IPA, profile, certificate or private key is copied to artifacts.
        finally:
            for destination in installed_profiles:
                destination.unlink(missing_ok=True)
            if keychain and keychain.exists():
                command(["security", "delete-keychain", str(keychain)], env, private=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mode", choices=["unsigned", "signed"], required=True)
    arguments = parser.parse_args()
    try:
        build(arguments.mode)
    except Exception as error:
        print(f"::error::{error}", file=sys.stderr)
        sys.exit(1)
