# Work to resume

Snapshot: 17 November 2026, updated with M1 validation on 7 December 2026. “Implemented in source” means code and supporting tests/docs are present, not that the original user scenario has been proven fixed in this migration run.

## First continuation

- [ ] Recover or reproduce the final preview-success/save-failure report on a Mac. The M1 reproduced and fixed an expired-session HTTP 401 case. The historical URL and diagnostic error are absent from the prompt cache. Inspect `LocalMediaAcquirer`, `DownloadPipeline`, `SiteSessionStore`, `SiteRecoveryTests` and `LiveDownloadVerificationTests`; preserve the selected format, session, time range and metadata from preview through final acquisition.
- [ ] Verify the original silent/wrong-duration M4A case using an available permitted fixture. `AudioContainerRepair` and output audio decoding are implemented; the generated fragmented AAC and silence regressions passed on M1. The exact Music item remains unverified.
- [ ] Complete native validation and capture UI/assistive verification for the picker, trim handles, zoom/pan, approximate thumbnails, selection playback and site reconnect states. Automated AppKit actions, snapshots and streaming fixtures passed on M1. Hands-on VoiceOver, keyboard focus, pointer dragging and provider sign-in remain open.
- [x] Meet the native coverage floors. The M1 measured 93.14% core and 83.77% app with pinned helpers installed. See [VALIDATION.md](VALIDATION.md).
- [x] Compare the preserved source at `da23a96` with `codex/resource-optimization` (`1f719942`). Of the 68 paths the optimization changed from their common base (`efc5d66`), 13 match the preserved snapshot exactly, 41 contain different changes, five retain the base version and nine are absent under their original paths. The optimization's onedir downloader packaging, packaging tests and measurement scripts warrant separate evaluation. The migration uses site-specific sessions in place of the two YouTube-specific files. No cherry-pick was applied.
- [x] Review `licensing/gpl-3` (`27f44255`) separately. It proposes GPL-3.0-only for original code and documentation, retains the historical Apache license, and changes bundled notices, packaging checks and public licensing text. Adoption remains a separate maintainer decision.
- [x] Reconcile the [repository](../REPOSITORY.md) and [release](../RELEASING.md) documentation with the preserved Harbor workflow's triggers, outputs and draft behavior.
- [x] Reconcile the vendored Harbor SDK with committed upstream sources and regenerate its lock. The 19 file hashes and snapshot digest match the original SDK.
- [ ] Validate Harbor packaging on Apple silicon. Verify the required Eucrante DMG, checksums, provenance and clean-machine checks before a public binary release.

## Existing implementation to retain

- Safari Favorites button and bounded, verified media picker: `SafariPageButton`, `PagePicker.js`, `PagePickerModel` and browser/native picker tests.
- Full-scan optimization and cached results: historical 64-link runs recorded 13.06× and 11.81× completion speedups; first-result latency was slower. Do not promise a universal tenfold speedup. Benchmark JSON and inputs are preserved.
- Trim handles, exact timestamps, zoom/pan, thumbnails and selection playback: `TrimEditorView`, `TrimPreviewModel`, `TrimTimelineGeometry`, `TimelineMedia` and related tests.
- Square cover treatments and Music metadata: `CoverEditor`, `CoverRenderer`, `CoverStyle`, `MusicMetadataEditor` and cover/save-editing tests.
- Site-specific private sessions, truthful auth diagnostics and reconnect/recheck: `SiteSessionStore`, `SiteSignInView`, `MediaSite` and diagnostics/recovery tests.
- HEVC conversion where required, immutable per-job options, FIFO/concurrency, cancellation/retry and v3 persistence: core acquisition/processing, `DownloadQueue`, `DownloadPipeline`, `DownloadWorkspace` and `JobStore`.

## Existing roadmap and repository work

Carry forward [ROADMAP.md](../ROADMAP.md), particularly clean-machine first launch/permissions/relaunch recovery, licensed SDR/HDR and channel-layout fixtures, first reviewed public preview, future notarized distribution, and either a reviewed signed update feed with key recovery or automatic updates remaining disabled. AV1/HDR guarantees, batch metadata/templates and new-provider guarantees remain future work.

Open pull requests at discovery:

- [#1: GitHub Actions dependency group](https://github.com/chai-in/Eucrante/pull/1).
- [#2: Wrangler dependency group](https://github.com/chai-in/Eucrante/pull/2).
- [#3: sharp and Wrangler](https://github.com/chai-in/Eucrante/pull/3).
- [#5: undici and Wrangler](https://github.com/chai-in/Eucrante/pull/5).

No open issue records or tagged GitHub releases were returned. These PRs are inventory, not merge instructions; refresh their status and identify overlapping updates before acting.

## Migration completion, once the host is supplied

- [ ] Identify/link the owner's Linux T3 Code environment and chosen project path.
- [ ] Refresh the snapshot to include intervening work.
- [ ] Reconcile any unique changes in the older Windows mirror; its disk state was not accessible in this run.
- [ ] Transfer the private history/artifact bundle separately and verify its checksums.
- [ ] Clone the migration branch and register the project with portable build/test scripts.
- [ ] Supply the local-backup design instructions/reference guide to the destination agent.
- [ ] Run portable checks on the actual Linux machine, then establish an available Mac validation route.
- [ ] Reconcile any recovered Desktop transcript with the nine-request reconstruction.
- [ ] Confirm source/history/task continuity before retiring old workspaces. No old workspace has been removed by this preparation.
