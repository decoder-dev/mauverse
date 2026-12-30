# MAUverse 1.12.6

Unsigned engineering release for Android and native SwiftUI iPhone, for
re-signing in an approved signing environment. Not a signed, device-approved
production release.

## Changes

- Added an explicit «Вся группа» schedule filter on Android and iPhone:
  common lessons and all subgroups are combined, duplicate lessons are removed,
  and simultaneous distinct lessons stay visible.
- Individual subgroup, teacher and room filtering remain available. Improved
  loading, refresh, error handling and selection preservation.
- Hardened Android news and calendar loading, cancellation, retry and feed
  rendering.
- Improved iPhone schedule timeline, accessibility, group/account refresh and
  stale-response prevention.
- Fixed API handling of simultaneous lessons, exact parent UID subgroup
  membership, RSS decoding and upstream failure handling.
- Rotated the Android domain-scoped compatibility intermediate from retired R13 to the verified Let’s Encrypt YR2 served by the university API. HTTPS-only and hostname restrictions are unchanged.
- Extended regression tests and CI verification on both platforms.

## Artifacts

| Client | Version | Build |
| --- | --- | --- |
| Android (MAUI) | 1.12.6 | 43 |
| iPhone (SwiftUI) | 1.12.6 | 41 |

- Unsigned Android AAB and unsigned iPhone IPA; signing is not performed by CI.
- The publication job requires successful backend, container, Android and iPhone
  jobs on the same release commit, exact artifact checksums, and version checks.
- The iPhone bundle must contain the documented public-schedule-only token;
  no placeholder is accepted for publication.
- See the attached metadata and checksums for the exact release commit.
  Device and production promotion gates are separate; see
  [RELEASE_CHECKLIST.md](RELEASE_CHECKLIST.md).
