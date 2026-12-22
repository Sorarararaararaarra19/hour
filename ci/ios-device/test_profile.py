import copy
import datetime as dt
import unittest
from build import validate_profile


class ProfileValidationTests(unittest.TestCase):
    def setUp(self):
        self.now = dt.datetime(2026, 12, 13, tzinfo=dt.timezone.utc)
        self.profile = {
            "UUID": "12345678-1234-1234-1234-123456789ABC",
            "TeamIdentifier": ["TESTTEAM01"], "Platform": ["iOS"],
            "ExpirationDate": dt.datetime(2027, 12, 13),
            "DeveloperCertificates": [b"synthetic-public-certificate"],
            "Entitlements": {"application-identifier": "PREFIX0001.com.example.hour", "get-task-allow": False}
        }

    def check(self, profile):
        return validate_profile(profile, "TESTTEAM01", "com.example.hour", self.now)

    def test_accepts_distribution_and_legacy_app_id_prefix(self):
        self.assertEqual(self.check(self.profile), self.profile["UUID"])

    def test_both_profiles_must_authorize_the_widget_group(self):
        group = "group.com.example.hour"
        for bundle_id in ("com.example.hour", "com.example.hour.widgets"):
            with self.subTest(bundle_id=bundle_id):
                self.profile["Entitlements"]["application-identifier"] = "PREFIX0001." + bundle_id
                self.profile["Entitlements"]["com.apple.security.application-groups"] = ["group.com.example.other"]
                with self.assertRaisesRegex(ValueError, "widget App Group"):
                    validate_profile(self.profile, "TESTTEAM01", bundle_id, self.now, app_group=group)
                self.profile["Entitlements"]["com.apple.security.application-groups"].append(group)
                self.assertEqual(validate_profile(self.profile, "TESTTEAM01", bundle_id, self.now, app_group=group),
                                 self.profile["UUID"])

    def test_rejects_another_team(self):
        self.profile["TeamIdentifier"] = ["OTHERTEAM1"]
        with self.assertRaisesRegex(ValueError, "different Apple team"):
            self.check(self.profile)

    def test_rejects_wrong_bundle_and_wildcard(self):
        for identifier in ["PREFIX0001.com.example.other", "PREFIX0001.com.example.*"]:
            with self.subTest(identifier=identifier):
                self.profile["Entitlements"]["application-identifier"] = identifier
                with self.assertRaisesRegex(ValueError, "explicit bundle ID"):
                    self.check(self.profile)

    def test_rejects_development(self):
        self.profile["Entitlements"]["get-task-allow"] = True
        with self.assertRaisesRegex(ValueError, "development profile"):
            self.check(self.profile)

    def test_rejects_adhoc_and_enterprise(self):
        for field, value in [("ProvisionedDevices", ["synthetic-device"]), ("ProvisionsAllDevices", True)]:
            with self.subTest(field=field):
                profile = copy.deepcopy(self.profile)
                profile[field] = value
                with self.assertRaisesRegex(ValueError, "Ad Hoc or Enterprise"):
                    self.check(profile)

    def test_rejects_expired_profile(self):
        self.profile["ExpirationDate"] = self.now - dt.timedelta(seconds=1)
        with self.assertRaisesRegex(ValueError, "expired"):
            self.check(self.profile)

    def test_rejects_other_platform(self):
        self.profile["Platform"] = ["tvOS"]
        with self.assertRaisesRegex(ValueError, "not for iOS"):
            self.check(self.profile)

    def test_rejects_missing_certificate_and_invalid_uuid(self):
        self.profile["DeveloperCertificates"] = []
        with self.assertRaisesRegex(ValueError, "no signing certificate"):
            self.check(self.profile)
        self.profile["DeveloperCertificates"] = [b"synthetic"]
        self.profile["UUID"] = "../../not-a-profile"
        with self.assertRaisesRegex(ValueError, "UUID is invalid"):
            self.check(self.profile)


if __name__ == "__main__":
    unittest.main()
