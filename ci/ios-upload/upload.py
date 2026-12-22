"""Read-only Apple authentication preflight; upload requires exact-commit approval."""
import argparse
import base64
import importlib.util
import json
import os
from pathlib import Path
import plistlib
import re
import subprocess
import sys
import tempfile
import time
import urllib.error
import urllib.request
import zipfile

REPOSITORY = "Sorarararaararaarra19/hour"
BRANCH = "refs/heads/codex/hour-ios-local-memory"
APP_ID = "6846750624"
BUNDLE_ID = "com.sorarararaararaarra19.hour"
KEY_ID = "BJ99KFPCP3"
ISSUER_ID = "870f5a8f-672b-4873-a991-9503cc412292"


def trusted_context(env):
    if (env.get("GITHUB_ACTIONS") != "true" or env.get("GITHUB_REPOSITORY") != REPOSITORY
            or env.get("GITHUB_REF") != BRANCH
            or env.get("GITHUB_EVENT_NAME") not in ("push", "workflow_dispatch")):
        raise ValueError("Only a trusted hour branch push or manual run is allowed")
    if not re.fullmatch(r"[0-9a-f]{40}", env.get("GITHUB_SHA", "")):
        raise ValueError("A full commit SHA is required")


def require_upload_approval(env):
    trusted_context(env)
    if env.get("HOUR_TESTFLIGHT_APPROVED_SHA") != env["GITHUB_SHA"]:
        raise ValueError("Upload is not approved for this exact commit")


def der_to_jose(signature):
    # P-256 ECDSA signatures fit short DER lengths (maximum 72 bytes).
    if len(signature) < 8 or signature[0] != 0x30 or signature[1] != len(signature) - 2:
        raise ValueError("Invalid ECDSA DER sequence")
    offset = 2
    numbers = []
    for _ in range(2):
        if offset + 2 > len(signature) or signature[offset] != 2:
            raise ValueError("Invalid ECDSA DER integer")
        length = signature[offset + 1]
        offset += 2
        value = signature[offset:offset + length]
        if not value or len(value) != length or value[0] & 0x80:
            raise ValueError("Invalid ECDSA integer length or sign")
        if len(value) > 1 and value[0] == 0:
            if not value[1] & 0x80:
                raise ValueError("Non-minimal ECDSA integer")
            value = value[1:]
        if len(value) > 32 or not any(value):
            raise ValueError("Invalid P-256 scalar")
        numbers.append(value.rjust(32, b"\0"))
        offset += length
    if offset != len(signature):
        raise ValueError("Trailing ECDSA data")
    return b"".join(numbers)


def b64url(value):
    return base64.urlsafe_b64encode(value).rstrip(b"=").decode("ascii")


def run_private(args, env, data=None):
    result = subprocess.run(args, env=env, input=data, capture_output=True, timeout=900)
    if result.returncode:
        raise RuntimeError(f"{Path(args[0]).name} failed (exit {result.returncode}); private output withheld")
    return result.stdout


def make_read_token(key, env):
    now = int(time.time())
    header = {"alg": "ES256", "kid": KEY_ID, "typ": "JWT"}
    payload = {"iss": ISSUER_ID, "iat": now, "exp": now + 120,
               "aud": "appstoreconnect-v1", "scope": [f"GET /v1/apps/{APP_ID}"]}
    body = ".".join(b64url(json.dumps(item, separators=(",", ":")).encode())
                    for item in (header, payload))
    signature = run_private(["/usr/bin/openssl", "dgst", "-sha256", "-sign", str(key)], env, body.encode())
    return body + "." + b64url(der_to_jose(signature))


def verify_app(document):
    app = document.get("data", {})
    if app.get("id") != APP_ID or app.get("type") != "apps":
        raise ValueError("Apple returned a different app record")
    if app.get("attributes", {}).get("bundleId") != BUNDLE_ID:
        raise ValueError("Apple app record has a different Bundle ID")


def check_authentication(key, env):
    token = make_read_token(key, env)
    request = urllib.request.Request(f"https://api.appstoreconnect.apple.com/v1/apps/{APP_ID}",
                                     headers={"Authorization": "Bearer " + token})
    try:
        with urllib.request.urlopen(request, timeout=60) as response:
            document = json.load(response)
    except urllib.error.HTTPError as error:
        raise RuntimeError(f"Apple authentication/app read failed (HTTP {error.code}); no upload attempted") from None
    except urllib.error.URLError:
        raise RuntimeError("Apple app read failed due to a network error; no upload attempted") from None
    finally:
        token = None
    verify_app(document)


def package_metadata(ipa):
    with zipfile.ZipFile(ipa) as package:
        info = plistlib.loads(package.read("Payload/Hour.app/Info.plist"))
    if info.get("CFBundleIdentifier") != BUNDLE_ID:
        raise ValueError("IPA has a different Bundle ID")
    for field in ("CFBundleVersion", "CFBundleShortVersionString"):
        if not re.fullmatch(r"[0-9]+(?:\.[0-9]+){0,2}", info.get(field, "")):
            raise ValueError("IPA has an invalid version")
    return info


def altool(ipa, key_directory, env, operation, evidence):
    child_env = {**env, "API_PRIVATE_KEYS_DIR": str(key_directory)}
    info = package_metadata(ipa)
    args = ["xcrun", "altool", operation]
    if operation == "--validate-app":
        args += ["-f", str(ipa)]
    elif operation == "--upload-package":
        args += [str(ipa), "--apple-id", APP_ID, "--bundle-id", BUNDLE_ID,
                 "--bundle-version", info["CFBundleVersion"],
                 "--bundle-short-version-string", info["CFBundleShortVersionString"]]
    else:
        raise ValueError("Unsupported Apple operation")
    args += ["--type", "ios", env.get("HOUR_ALTOOL_KEY_FLAG", "--apiKey"), KEY_ID,
             env.get("HOUR_ALTOOL_ISSUER_FLAG", "--apiIssuer"), ISSUER_ID, "--output-format", "json"]
    process = subprocess.run(args,
                             env=child_env, capture_output=True, text=True, timeout=1200)
    # Preserve Apple's product errors, never raw tool output, tokens or key material.
    errors = []
    parsed = False
    try:
        document = json.loads(process.stdout)
        if not isinstance(document, dict):
            raise ValueError("Expected an Apple result object")
        parsed = True
        for error in document.get("product-errors", []):
            errors.append({"code": error.get("code"), "message": str(error.get("message", ""))[:1500]})
    except (ValueError, AttributeError, TypeError):
        pass
    result = {"operation": operation, "exitCode": process.returncode, "errors": errors}
    (evidence / ("validation.json" if operation == "--validate-app" else "delivery.json")).write_text(
        json.dumps(result, indent=2) + "\n")
    if process.returncode or errors or not parsed:
        raise RuntimeError(f"Apple {operation} failed; see sanitized delivery/validation evidence")


def execute(mode):
    trusted_context(os.environ)
    if sys.platform != "darwin":
        raise ValueError("Use a GitHub-hosted macOS runner")
    if mode == "upload":
        require_upload_approval(os.environ)
    private_value = os.environ.pop("HOUR_ASC_PRIVATE_KEY_BASE64", "")
    if not private_value:
        raise ValueError("Missing HOUR_ASC_PRIVATE_KEY_BASE64")
    env = {key: value for key, value in os.environ.items()
           if key not in ("HOUR_CERTIFICATE_P12_BASE64", "HOUR_P12_PASSWORD", "HOUR_APPSTORE_PROFILE_BASE64")}
    spec = importlib.util.spec_from_file_location("hour_device_build", Path(__file__).parents[1] / "ios-device/build.py")
    device = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(device)
    xcode, sdk = device.select_xcode(env)
    evidence = Path("artifacts") / ("apple-auth" if mode == "preflight" else "apple-upload")
    evidence.mkdir(parents=True, exist_ok=True)
    result = {"commit": env["GITHUB_SHA"], "appID": APP_ID, "bundleID": BUNDLE_ID,
              "mode": mode, "xcode": xcode, "sdk": sdk, "uploaded": False}
    with tempfile.TemporaryDirectory(prefix="hour-apple-", dir=env["RUNNER_TEMP"]) as directory:
        key_directory = Path(directory)
        key = key_directory / f"AuthKey_{KEY_ID}.p8"
        try:
            decoded = base64.b64decode(private_value, validate=True)
        except ValueError:
            raise ValueError("API key Secret is not valid Base64") from None
        private_value = None
        key.write_bytes(decoded)
        key.chmod(0o600)
        decoded = None
        check_authentication(key, env)
        result["authenticationVerified"] = True
        help_process = subprocess.run(["xcrun", "altool", "--help"], env=env,
                                      capture_output=True, text=True, timeout=60)
        help_text = help_process.stdout + help_process.stderr
        (evidence / "altool-help.txt").write_text(help_text)
        # Recent Xcode versions print help to stderr and may use hyphenated flag names.
        key_flag = next((flag for flag in ("--api-key", "--apiKey") if flag in help_text), None)
        issuer_flag = next((flag for flag in ("--api-issuer", "--apiIssuer") if flag in help_text), None)
        (evidence / "summary.json").write_text(json.dumps(result, indent=2) + "\n")
        if (not key_flag or not issuer_flag
                or any(flag not in help_text for flag in ("--validate-app", "--upload-package"))):
            print(help_text, flush=True)  # Help contains no credentials or application data.
            raise RuntimeError("Installed altool does not support the required upload/authentication options")
        env.update(HOUR_ALTOOL_KEY_FLAG=key_flag, HOUR_ALTOOL_ISSUER_FLAG=issuer_flag)
        result["uploadToolVerified"] = True
        if mode == "upload":
            def deliver(ipa, archive_result, build_env):
                require_upload_approval(os.environ)
                if archive_result.get("bundleID") != BUNDLE_ID:
                    raise ValueError("Refusing to upload another app")
                delivery_env = {**build_env, "HOUR_ALTOOL_KEY_FLAG": key_flag,
                                "HOUR_ALTOOL_ISSUER_FLAG": issuer_flag}
                altool(ipa, key_directory, delivery_env, "--validate-app", evidence)
                altool(ipa, key_directory, delivery_env, "--upload-package", evidence)
                result.update(uploaded=True, buildNumber=archive_result["buildNumber"],
                              appleProcessing="pending", testersAdded=False, appStoreRelease=False)
            device.build("signed", export_consumer=deliver)
        (evidence / "summary.json").write_text(json.dumps(result, indent=2) + "\n")
        print(json.dumps(result, indent=2), flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--mode", choices=("preflight", "upload"), default="preflight")
    try:
        execute(parser.parse_args().mode)
    except Exception as error:
        print(f"::error::{error}", file=sys.stderr)
        sys.exit(1)
