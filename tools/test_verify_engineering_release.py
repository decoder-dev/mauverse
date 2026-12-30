"""Public-release verifier regression fixtures: no real tokens or artifacts."""

from pathlib import Path
import plistlib
import tempfile
import unittest
import zipfile

from verify_engineering_release import (
    ANDROID_NAME,
    IOS_NAME,
    ReleaseValidationError,
    digest,
    prepare,
)


class ReleaseVerifierTests(unittest.TestCase):
    commit = "a" * 40
    subject = "Release MAUverse 1.12.6"

    def setUp(self):
        self.temp = tempfile.TemporaryDirectory()
        self.addCleanup(self.temp.cleanup)
        self.repo = Path(self.temp.name)
        self.release = self.repo / "release"
        for p in ("mauverse_mobile", "MauverseIOS", "docs", "release/android", "release/ios"):
            (self.repo / p).mkdir(parents=True)
        (self.repo / "mauverse_mobile/mau.csproj").write_text(
            "<Project><PropertyGroup><ApplicationDisplayVersion>1.12.6</ApplicationDisplayVersion>"
            "<ApplicationVersion>43</ApplicationVersion></PropertyGroup></Project>",
            encoding="utf-8",
        )
        (self.repo / "MauverseIOS/project.yml").write_text(
            "        MARKETING_VERSION: 1.12.6\n        CURRENT_PROJECT_VERSION: 41\n",
            encoding="utf-8",
        )
        (self.repo / "docs/RELEASE_1.12.6.md").write_text("Notes", encoding="utf-8")
        self.android = self.release / "android" / ANDROID_NAME
        self.ios = self.release / "ios" / IOS_NAME
        self.write_aab()
        self.write_ipa()

    def finalize(self, path, *, commit=None):
        (path.parent / "checksums.txt").write_text(
            f"{digest(path)}  {path.name}\n", encoding="utf-8",
        )
        (path.parent / "build-metadata.txt").write_text(
            f"commit={commit or self.commit}\n", encoding="utf-8",
        )

    def write_aab(self, *, signed=False):
        with zipfile.ZipFile(self.android, "w") as archive:
            archive.writestr("base/manifest/AndroidManifest.xml", b"fixture")
            if signed:
                archive.writestr("META-INF/SIGNER.RSA", b"not a real signature")
        self.finalize(self.android)

    def write_ipa(self, *, token="fake-fixture-only", version="1.12.6", signed=False):
        with zipfile.ZipFile(self.ios, "w") as archive:
            archive.writestr("Payload/MAUverse.app/Info.plist", plistlib.dumps({
                "CFBundleIdentifier": "com.pmi4freal.mauverse3",
                "CFBundleExecutable": "MAUverse",
                "CFBundleShortVersionString": version,
                "CFBundleVersion": "41",
                "MAUverseScheduleToken": token,
            }))
            archive.writestr("Payload/MAUverse.app/MAUverse", b"fixture")
            if signed:
                archive.writestr("Payload/MAUverse.app/_CodeSignature/CodeResources", b"fixture")
        self.finalize(self.ios)

    def verify(self, subject=None):
        return prepare(self.repo, self.release, commit=self.commit, event="push",
                       subject=subject or self.subject)

    def test_prepares_verified_files(self):
        self.assertEqual(self.verify(), "1.12.6")
        self.assertEqual(digest(self.release / ANDROID_NAME), digest(self.android))
        self.assertEqual(digest(self.release / IOS_NAME), digest(self.ios))
        self.assertIn(self.commit, (self.release / "build-metadata.txt").read_text())
        self.assertNotIn("fake-fixture-only", (self.release / "build-metadata.txt").read_text())

    def test_wrong_commit_rejected(self):
        self.finalize(self.ios, commit="b" * 40)
        with self.assertRaisesRegex(ReleaseValidationError, "commit mismatch"):
            self.verify()

    def test_wrong_checksum_rejected(self):
        (self.android.parent / "checksums.txt").write_text(
            f"{'0' * 64}  {ANDROID_NAME}\n", encoding="utf-8",
        )
        with self.assertRaisesRegex(ReleaseValidationError, "checksum mismatch"):
            self.verify()

    def test_placeholder_rejected(self):
        self.write_ipa(token="mauverse-ci-placeholder")
        with self.assertRaisesRegex(ReleaseValidationError, "public-schedule-only token"):
            self.verify()

    def test_signed_aab_rejected(self):
        self.write_aab(signed=True)
        with self.assertRaisesRegex(ReleaseValidationError, "signing material"):
            self.verify()

    def test_signed_ipa_rejected(self):
        self.write_ipa(signed=True)
        with self.assertRaisesRegex(ReleaseValidationError, "signing material"):
            self.verify()

    def test_wrong_version_rejected(self):
        self.write_ipa(version="1.12.5")
        with self.assertRaisesRegex(ReleaseValidationError, "version mismatch"):
            self.verify()

    def test_ordinary_push_rejected(self):
        with self.assertRaisesRegex(ReleaseValidationError, "release subject|Release subject"):
            self.verify("Fix schedule")


if __name__ == "__main__":
    unittest.main()
