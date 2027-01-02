import unittest
from build import CLOUD_CONTAINER, validate_cloud_entitlements


class CloudSigningTests(unittest.TestCase):
    def setUp(self):
        self.entitlements = {
            "com.apple.developer.icloud-container-identifiers": [CLOUD_CONTAINER],
            "com.apple.developer.icloud-services": ["CloudKit"],
            "com.apple.developer.icloud-container-environment": "Production",
        }

    def test_accepts_exact_production_signature(self):
        validate_cloud_entitlements(self.entitlements)

    def test_apple_profile_wildcard_is_not_accepted_as_an_app_signature(self):
        self.entitlements["com.apple.developer.icloud-services"] = "*"
        self.entitlements["com.apple.developer.icloud-container-environment"] = ["Production", "Development"]
        validate_cloud_entitlements(self.entitlements, profile=True)
        with self.assertRaisesRegex(ValueError, "wildcard"):
            validate_cloud_entitlements(self.entitlements)

    def test_rejects_missing_wrong_or_extra_containers(self):
        for containers in ([], ["iCloud.other.app"], [CLOUD_CONTAINER, "iCloud.other.app"]):
            with self.subTest(containers=containers):
                self.entitlements["com.apple.developer.icloud-container-identifiers"] = containers
                with self.assertRaisesRegex(ValueError, "exactly"):
                    validate_cloud_entitlements(self.entitlements, profile=True)

    def test_rejects_non_cloudkit_service(self):
        self.entitlements["com.apple.developer.icloud-services"] = ["CloudDocuments"]
        with self.assertRaisesRegex(ValueError, "CloudKit"):
            validate_cloud_entitlements(self.entitlements, profile=True)

    def test_rejects_development_or_missing_environment(self):
        for environment in (None, "Development", ["Development"]):
            for profile in (True, False):
                with self.subTest(environment=environment, profile=profile):
                    self.entitlements["com.apple.developer.icloud-container-environment"] = environment
                    with self.assertRaisesRegex(ValueError, "Production"):
                        validate_cloud_entitlements(self.entitlements, profile=profile)

    def test_widget_rejects_cloud_access_even_in_profile(self):
        validate_cloud_entitlements({"com.apple.security.application-groups": ["synthetic-group"]}, widget=True)
        for key, value in self.entitlements.items():
            for profile in (True, False):
                with self.subTest(key=key, profile=profile):
                    with self.assertRaisesRegex(ValueError, "Widget"):
                        validate_cloud_entitlements({key: value}, profile=profile, widget=True)
