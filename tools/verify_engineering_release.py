"""Fail-closed preparation of unsigned public engineering-release assets."""

from __future__ import annotations

import hashlib
import os
from pathlib import Path
import plistlib
import re
import shutil
import subprocess
import sys
import xml.etree.ElementTree as ET
import zipfile


ANDROID_NAME = "mauverse-android-arm64-unsigned.aab"
IOS_NAME = "mauverse-native-ios-arm64-unsigned.ipa"
PACKAGE_ID = "com.pmi4freal.mauverse3"


class ReleaseValidationError(ValueError):
    """An error whose message contains only validator-authored text."""


def require(condition: bool, message: str) -> None:
    if not condition:
        raise ReleaseValidationError(message)


def digest(path: Path) -> str:
    with path.open("rb") as stream:
        return hashlib.file_digest(stream, "sha256").hexdigest()


def source_versions(repo: Path) -> tuple[str, str, str]:
    android = ET.parse(repo / "mauverse_mobile/mau.csproj")
    ios = (repo / "MauverseIOS/project.yml").read_text(encoding="utf-8")
    version = android.findtext(".//ApplicationDisplayVersion") or ""
    android_code = android.findtext(".//ApplicationVersion") or ""
    ios_versions = re.findall(r"^\s+MARKETING_VERSION:\s*([0-9.]+)\s*$", ios, re.M)
    ios_codes = re.findall(r"^\s+CURRENT_PROJECT_VERSION:\s*([0-9]+)\s*$", ios, re.M)
    require(bool(re.fullmatch(r"[0-9]+\.[0-9]+\.[0-9]+", version)), "Invalid version")
    require(ios_versions == [version], "Android and iPhone versions differ")
    require(bool(re.fullmatch(r"[1-9][0-9]*", android_code)), "Invalid Android version code")
    require(len(ios_codes) == 1 and int(ios_codes[0]) > 0, "Invalid iPhone build")
    return version, android_code, ios_codes[0]


def check_artifact(directory: Path, filename: str, commit: str) -> Path:
    metadata = (directory / "build-metadata.txt").read_text(encoding="utf-8")
    require(re.findall(r"^commit=(.+)$", metadata, re.M) == [commit], "Artifact commit mismatch")
    path = directory / filename
    checksum = (directory / "checksums.txt").read_text(encoding="utf-8").strip()
    require(checksum == f"{digest(path)}  {filename}", "Artifact checksum mismatch")
    return path


def verify_aab(path: Path) -> None:
    with zipfile.ZipFile(path) as archive:
        files = archive.namelist()
        require("base/manifest/AndroidManifest.xml" in files, "AAB is missing its base manifest")
        require(not any(re.fullmatch(r"META-INF/(?:[^/]+\.(?:SF|RSA|DSA|EC)|SIG-[^/]+)", name, re.I)
                        for name in files), "AAB contains JAR signing material")
        require(archive.testzip() is None, "AAB ZIP integrity failed")


def verify_ipa(path: Path, version: str, build: str) -> None:
    with zipfile.ZipFile(path) as archive:
        files = archive.namelist()
        root_plists = [name for name in files if re.fullmatch(r"Payload/[^/]+\.app/Info\.plist", name)]
        require(len(root_plists) == 1, "IPA must contain one root application")
        plist_name = root_plists[0]
        info = plistlib.loads(archive.read(plist_name))
        require(info.get("CFBundleIdentifier") == PACKAGE_ID, "IPA identifier mismatch")
        require(info.get("CFBundleShortVersionString") == version, "IPA version mismatch")
        require(str(info.get("CFBundleVersion")) == build, "IPA build number mismatch")
        executable = info.get("CFBundleExecutable", "")
        require(isinstance(executable, str) and bool(re.fullmatch(r"[^/\\]+", executable)),
                "IPA executable name missing")
        executable_name = plist_name.rsplit("/", 1)[0] + "/" + executable
        require(executable_name in files, "IPA executable missing")
        require(archive.getinfo(executable_name).file_size > 0, "IPA executable empty")
        require(not any("_CodeSignature" in name.split("/") or name.endswith("/embedded.mobileprovision")
                        for name in files), "IPA contains signing material")
        # This documented, deliberately embedded schedule-only token is not
        # printed, written to metadata, or ever included in an error message.
        token = info.get("MAUverseScheduleToken")
        require(isinstance(token, str) and bool(token.strip())
                and token != "mauverse-ci-placeholder" and "$(" not in token,
                "IPA has no configured public-schedule-only token")
        require(archive.testzip() is None, "IPA ZIP integrity failed")


def prepare(repo: Path, destination: Path, *, commit: str, event: str, subject: str) -> str:
    require(bool(re.fullmatch(r"[0-9a-f]{40}", commit)), "Invalid commit SHA")
    version, android_code, ios_build = source_versions(repo)
    require(event in {"push", "workflow_dispatch"}, "Unsupported release event")
    if event == "push":
        require(subject == f"Release MAUverse {version}", "Release subject and source version do not match")
    require((repo / f"docs/RELEASE_{version}.md").is_file(), "Versioned release notes missing")
    aab = check_artifact(destination / "android", ANDROID_NAME, commit)
    ipa = check_artifact(destination / "ios", IOS_NAME, commit)
    verify_aab(aab)
    verify_ipa(ipa, version, ios_build)
    for artifact in (aab, ipa):
        shutil.copyfile(artifact, destination / artifact.name)
    (destination / "release-checksums.txt").write_text(
        "".join(f"{digest(destination / name)}  {name}\n" for name in (ANDROID_NAME, IOS_NAME)),
        encoding="utf-8",
    )
    (destination / "build-metadata.txt").write_text(
        f"commit={commit}\nversion={version}\nandroid_version_code={android_code}\n"
        f"ios_build={ios_build}\nsigned=false\nclassification=unsigned-engineering-release\n",
        encoding="utf-8",
    )
    return version


def main() -> None:
    repo = Path(__file__).resolve().parents[1]
    require(os.environ.get("GITHUB_REF") == "refs/heads/main", "Release must run on main")
    require(os.environ.get("RELEASE_REQUESTED") == "true", "No explicit release request")
    commit = os.environ.get("GITHUB_SHA", "")
    checked_out = subprocess.check_output(["git", "rev-parse", "HEAD"], cwd=repo, text=True).strip()
    require(checked_out == commit, "Checked-out source differs from release commit")
    subject = subprocess.check_output(["git", "log", "-1", "--format=%s"], cwd=repo, text=True).strip()
    version = prepare(repo, Path(sys.argv[1]), commit=commit, event=os.environ.get("GITHUB_EVENT_NAME", ""),
                      subject=subject)
    print(f"version={version}")


if __name__ == "__main__":
    try:
        main()
    except (OSError, ValueError, zipfile.BadZipFile, ET.ParseError) as error:
        # Never log plist values or exception payloads from parsed package data.
        if isinstance(error, ReleaseValidationError):
            print(f"Release validation failed: {error}", file=sys.stderr)
        else:
            print("Release validation failed: unreadable or invalid release input", file=sys.stderr)
        raise SystemExit(1) from None
