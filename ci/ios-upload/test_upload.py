import unittest
from unittest.mock import patch
import upload


class UploadSafetyTests(unittest.TestCase):
    def context(self):
        return dict(GITHUB_ACTIONS="true", GITHUB_REPOSITORY=upload.REPOSITORY,
                    GITHUB_REF=upload.BRANCH, GITHUB_EVENT_NAME="push", GITHUB_SHA="a" * 40)

    def test_no_approval_prevents_any_upload(self):
        with self.assertRaisesRegex(ValueError, "not approved"):
            upload.require_upload_approval(self.context())

    def test_another_commit_cannot_reuse_approval(self):
        env = self.context()
        env["HOUR_TESTFLIGHT_APPROVED_SHA"] = "b" * 40
        with self.assertRaisesRegex(ValueError, "not approved"):
            upload.require_upload_approval(env)

    def test_exact_commit_approval(self):
        env = self.context()
        env["HOUR_TESTFLIGHT_APPROVED_SHA"] = env["GITHUB_SHA"]
        upload.require_upload_approval(env)

    def test_untrusted_events_and_refs_rejected(self):
        for key, value in (("GITHUB_EVENT_NAME", "pull_request"), ("GITHUB_REF", "refs/heads/main"),
                           ("GITHUB_REPOSITORY", "someone/hour"), ("GITHUB_ACTIONS", "false")):
            with self.subTest(key=key):
                env = self.context()
                env[key] = value
                with self.assertRaises(ValueError):
                    upload.trusted_context(env)

    def test_short_sha_rejected(self):
        env = self.context()
        env["GITHUB_SHA"] = "abcdef1"
        with self.assertRaises(ValueError):
            upload.trusted_context(env)

    def test_positive_sign_padding_and_fixed_width(self):
        r = b"\0\x80" + b"\x01" * 31
        s = b"\x01"
        content = b"\x02" + bytes([len(r)]) + r + b"\x02\x01" + s
        actual = upload.der_to_jose(b"\x30" + bytes([len(content)]) + content)
        self.assertEqual(actual, r[1:] + s.rjust(32, b"\0"))

    def test_malformed_signatures_rejected(self):
        for value in (b"", b"\x30\x06\x02\x01\x80\x02\x01\x01",
                      b"\x30\x07\x02\x02\x00\x01\x02\x01\x01",
                      b"\x30\x06\x02\x01\x00\x02\x01\x01",
                      b"\x30\x06\x02\x01\x01\x02\x01\x01EXTRA"):
            with self.subTest(value=value):
                with self.assertRaises(ValueError):
                    upload.der_to_jose(value)

    def test_other_app_is_rejected(self):
        for app_id, bundle in (("1", upload.BUNDLE_ID), (upload.APP_ID, "com.other.app")):
            with self.assertRaises(ValueError):
                upload.verify_app({"data": {"id": app_id, "type": "apps", "attributes": {"bundleId": bundle}}})

    def test_expected_app_is_accepted(self):
        upload.verify_app({"data": {"id": upload.APP_ID, "type": "apps",
                                   "attributes": {"bundleId": upload.BUNDLE_ID}}})

    def test_preflight_token_is_short_lived_and_read_only(self):
        import base64
        import json
        signature = b"\x30\x06\x02\x01\x01\x02\x01\x01"
        with patch.object(upload.time, "time", return_value=1000), patch.object(upload, "run_private", return_value=signature):
            token = upload.make_read_token("fake.p8", {})
        payload = json.loads(base64.urlsafe_b64decode(token.split(".")[1] + "=="))
        self.assertEqual(payload["exp"] - payload["iat"], 120)
        self.assertEqual(payload["scope"], [f"GET /v1/apps/{upload.APP_ID}"])


if __name__ == "__main__":
    unittest.main()
