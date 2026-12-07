# Migration validation

Run on 17 November 2026 in an isolated checkout on Apple silicon, with full Xcode and Swift 6.4.2. The original development checkout was not used for builds and retains its uncommitted work.

Passed:

- `swift test -Xswiftc -warnings-as-errors`: 108 test cases across core and app suites, zero failures; five cases skipped. There were 103 non-skipped cases.
- `node --test Tests/Browser/PagePicker.test.mjs`: three tests passed.
- `npm run build`: static website validation, content hashes, cache rules and initial-resource budget passed (54,533 bytes before HTTP compression).
- `zsh -n Scripts/*.sh`: shell syntax passed.
- `swift format lint --strict --recursive Sources Tests Package.swift Scripts/render-app-icon.swift Scripts/render-dmg-background.swift`: passed.
- `swift build -Xswiftc -warnings-as-errors`: passed.
- `swift run EucranteCoreChecks`: all checks passed.
- Exact local-backup restore into a new folder: all 164 source files matched their SHA-256 records, the original Git status/index state was reproduced, offline bundle verification passed and `git fsck --full` found no corruption. Unreachable Git objects were retained.
- No matches for common credential-token/private-key patterns in the source selected for publication. Raw personal history, app jobs, authentication material and build artifacts were not selected for this public branch.

The five native skips were explicit:

- One fragmented AAC repair fixture needs the checksum-pinned local helper tools installed.
- Two live timeline/preview tests need `EUCRANTE_VERIFY_TIMELINE=1`.
- One existing-job pipeline test needs `EUCRANTE_VERIFY_JOB`.
- One real-provider scan benchmark needs `EUCRANTE_SCAN_INPUT`.

The required `./Scripts/check-coverage.sh 92 83` gate failed for the preserved development source. Its test execution still had zero failures and the same five skips. The exported coverage report measured:

| Target | Covered / total lines | Actual | Required |
| --- | --- | --- | --- |
| EucranteCore | 3,034 / 3,485 | 87.05% | 92% |
| EucranteApp | 5,540 / 7,395 | 74.91% | 83% |

The script stops at the first failing target; both values above were also read from the generated report. Thresholds were not changed. Keep this migration PR as a draft until the required coverage and the remaining validation are addressed.

No helper installation/release bundle build (`make app`), live provider/session checks, visual or assistive-technology review, clean-machine first launch, release signing/notarization, production deployment or actual Linux execution is claimed. Historical scan benchmark results are retained as historical evidence.

## Linux verification on 7 December 2026

Tested the preserved source at `da23a96` in a fresh x86_64 Linux checkout with Node 26.14.0 and npm 12.2.3.

- `node --test Tests/Browser/PagePicker.test.mjs` passed all three tests, with zero skips.
- `npm run build` built the fingerprinted site and passed link, asset hash, cache and initial-resource budget checks (54,533 bytes before HTTP compression).
- `python3 HarborIntegration/embed.py --verify-sdk` verified the vendored file set and hashes. The original lock recorded a dirty upstream checkout. All 19 SDK files, including the package manifest and notice, matched the corresponding files in [Harbor commit 436513d](https://github.com/chai-in/harbor/commit/436513d7586f8e61e5af12a94128432d0e37e3d4). Regenerating the lock from that commit reproduced the original snapshot digest. Native packaging still needs validation.

The designated migration destination was still pending at the time of the Linux check.

## M1 verification on 7 December 2026

A separate checkout matched PR #6 at `ffbefc8a`. On arm64 macOS 27.3 with Xcode 27.3 (27C5020n) and Swift 6.4.2, that checkout reproduced the November coverage figures exactly. The shared checkout and personal job history were left in place.

- At `f02dd60`, `make coverage` with the project’s pinned helpers ran 113 native cases, with zero failures and four opt-in skips. Core covered 3,247 of 3,486 lines (93.14%, floor 92%). App covered 6,195 of 7,395 lines (83.77%, floor 83%). The floors and coverage script are unchanged.
- A generated four-second audio fixture on loopback required a temporary WebKit session cookie. Expiring the session after preview made the real downloader return HTTP 401. Before the fix, the app reported a network failure and offered no reconnect. After the fix, reconnect retried the same job and published one M4A with the original Music preset, edited title and 1.5-second trim. The failed attempt published no files. The historical site's URL, error and job ID are still unavailable.
- The fragmented AAC fixture reported over 7.9 seconds before repair and approximately four seconds after repair. The compressed packets matched the generated source. The silence test rejected silent input before publication. The original Music library item and its expected duration still need confirmation.
- AppKit accessibility actions adjusted both trim handles, zoomed, panned and reset the timeline. The picker exposed site-specific reconnect, retry and verified selection. Choosing the item opened the editor without queuing a save. Generated storyboard cells retained their expected colours when playback was denied. The `EUCRANTE_UI_SNAPSHOT_DIRECTORY` test option captures local PNGs, including light and dark picker, reconnect and panned trim views. Hands-on VoiceOver, keyboard focus order, pointer dragging and the actual provider sign-in still need review.
- Separate live runs covered three of the four opt-in skips. Public MP4 selection playback stopped at two seconds. YouTube returned five storyboard frames and refused the playback stream; the app diagnosed the refusal. The documented 64-link scan verified 63 items, met its expected count, and reused the cache. The fourth opt-in requires an explicitly selected existing job (`EUCRANTE_VERIFY_JOB`).
- Strict formatting, warnings-as-errors build, core checks, individual shell script syntax checks, all three browser tests, the website build (54,533 bytes), and the Harbor SDK snapshot check passed. The arm64 app and its nested tools passed ad-hoc signature verification. A local development DMG passed `hdiutil verify`.

The PR’s draft hold remains open for the original reports and manual native verification. Public packaging, tagged Harbor assets, release checksums and provenance, and clean-machine verification remain release work.
