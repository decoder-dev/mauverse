# iPhone timetable regression tests

From the repository root, run `swift test --package-path MauverseIOS` (Swift 5.9+).
The Swift package compiles the same Foundation/Observation schedule model as the app;
no simulator, live credentials, schedule token, Keychain or HTTP calls are involved.
Tests fix the clock, supply two in-memory timetables, and hold/release individual
responses to exercise cancellation and out-of-order results deterministically.

For a UI check, generate the app with XcodeGen as documented in the root README.
On a simulator or iPhone, select a group in Profile, load Schedule, then select a
different group. The header, filters and classes should all belong to the replacement
group. With VoiceOver enabled, choose a date in the horizontal strip and verify the
full date and selected state; try a large Dynamic Type size. Repeat with the phone's
time zone outside Moscow: campus dates and displayed class times should not shift.
For a group with two or more subgroups, select «Вся группа» and verify that the
common class appears once while simultaneous subgroup classes with different
rooms or teachers both remain visible. Choose each subgroup and check that
common classes remain included, then switch back to «Вся группа». Verify the
selected chip with VoiceOver and teacher/room filters in each scope. Refreshing
must not reset a manually selected scope. If subgroup data cannot be retrieved,
the view must explicitly identify the main-group-only fallback and offer retry.
The standalone tests do not replace this check or the unsigned iOS Release build.
