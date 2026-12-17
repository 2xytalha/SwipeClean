# Dustlet development — source of truth

- Bundle ID: com.talhaates.dustlet. iOS 18+. Soft Indigo / Dust D.
- No legacy migration; old SwipeClean releases retained.
- Do not force an entire phase into one release. Split complex work into two or three cohesive increments when needed. Fix existing incomplete features before starting Phase 4. Distinguish implemented, build-verified and device-verified.
- English and Turkish during phases 1–3; retain existing translations, finish all 12 languages and RTL QA in phase 4.
- Unsigned device IPA only; no simulator, Apple Distribution, TestFlight or App Store setup until phase 4.
- Prereleases use dustlet-v tags; never replace old artifacts or change the old SwipeClean latest release.
- Do not claim successful build or real-device testing until verified. No automated destructive operations.
- Record each phase's implemented features, limitations and QA here to reduce chat context.

## Phase 1 — v0.3.0
Implemented initial versions of all 12 selected features: Vision similarity, best shot, possible closed eyes, exposure, accidental shots, edited-copy suggestions, similar/possible duplicate videos, still copy from Live Photo, burst groups, RAW review/export, empty-album removal, swipe into albums.
Local image/video comparisons are bounded, heuristics may miss or misclassify. Album deletion requires full permission and revalidation. Live Photo conversion saves a new still, original kept. On-device validation pending.

## Phase 2 — v0.4.0
Implemented first versions of all 10 Media Studio tools: batch photo and video compression, per-item target size (best effort), JPEG/PNG/HEIC, resolution/FPS conversion, trim, GIF (10 seconds/640px), frame extraction, batch photo resize, before/after comparison. Batch limit 20. Outputs are new files, explicit save only. Local learning (opt-in), personalized category suggestions, estimated storage target, multiple named persisted smart rules, reference search (up to 1,500 recent local images, 100 results). No automatic deletion. English/Turkish added. Build v0.4.0 succeeded and prerelease exists; device QA pending.

## Phase 3 — v0.5.0
Initial implementations: People (8) — swipe review, possible duplicates and same-number detection, incomplete records, same-container equivalent-vCard merge with group membership checks, selected phone formatting, group creation/rename/membership, VCF export/import, AES-GCM device-bound contact archive and automatic encrypted backups before contact edits. Life (4) — swipe events, possible duplicate events, completed and overdue reminder review. Files (3) — scoped folder SHA-256 duplicate detection, large-file review, audio playback and M4A trimming. Explicit confirmations for destructive operations. Limited contacts access is read-only; mutations require full permission. Calendar covers past two years/next year and excludes recurring, invited and read-only events. Folder scan caps at 5,000 files; file deletion may be permanent. Build v0.5.0 succeeded (49769631879); device QA pending.

## Repair track — before Phase 4
The audit in docs/dustlet-quality-audit.md is the source of truth for unfinished behavior. Expanded repair A (v0.5.1 build 7): grouped review, actual verified resource sizes, RAW metadata/rendered copies, sparse long-range anchors and possible same-aspect edits; build succeeded, device validation pending. Do not count first implementations as finished.

Repair B checkpoint (v0.5.2 build 8): target bitrate encoder with full-duration/audio-track checks, actual output dimensions/FPS, shared preview zoom, before/after video players, trim and frame previews, individual save, photo cancellation. Build 49789209677 succeeded; device testing pending. No new phase.

Repair C1 checkpoint (v0.5.3 build 9): safe complementary phone/email merge with preview, same-account checks and group preservation, region-aware formatting, stale-record revalidation, portable password-encrypted vCard archive and local archive cleanup. Build 49790782465 succeeded; device QA pending.

Repair C2 checkpoint (v0.5.4 build 10): recurring calendar occurrence review, date-only due semantics, fresh deletion checks, scoped folder lease and coordinated duplicate revalidation, incomplete scan reporting, audio range preview and verified export. Build/device QA pending. No Phase 4.

Cross-cutting checkpoint (v0.5.5 build 11): persistent group keeper constraints, photo revision snapshots, exact deletion list check, PhotoKit change observer, preview memory and lifecycle improvements, VoiceOver swipe actions, 14 pure Swift regression assertions and real-device checklist. Build/device QA pending. No Phase 4.

Design checkpoint (v0.5.6 build 12): five-tab navigation, shared Soft Indigo component system, grouped home/tools/cleaning areas, six-page onboarding, module headers, Dynamic Type grids and reduced-motion feedback. v0.5.5 CI passed 14 assertions and IPA build. Design build and physical-device QA pending. No Phase 4.

## Remaining quality gaps (audit before final)
- Multiple named rules implemented in phase 3 (up to 50); device QA pending.
- Repair A adds separate SHA-256 verification for local, single-resource, unedited photos and videos; visual matching remains distinct. Candidate metadata limits coverage; initial repair build 49770648692 succeeded; expanded repair build 49772379089 succeeded (attempt 4); device QA pending.
- Target bitrate encoding, zoom and side-by-side playback implemented in v0.5.2; physical-device QA remains.
- Complementary phone/email merge implemented in v0.5.3 when other exported fields agree; account-specific coverage and device QA remain.
- Real-device performance, matching accuracy, account permissions, file-provider behavior, data restoration and accessibility tests.
- Portable password-encrypted vCard archive implemented in v0.5.3; full account backup is not guaranteed; cross-device QA remains.

## Phase 4 — v1.0.0
Face ID, share extension, performance, accessibility, all 12 locales, final QA, and only then Apple/App Store workflows. Pending.

## v0.5.7 user feedback repair
Shared, non-restarting scan across categories, concurrent all-media review, local revision-checked scan cache, categorized filter sheet, native folder selection and auto scan, home wordmark fix, Turkish copy terminology. English/Turkish, unsigned build 13. No Phase 4 yet. iOS background suspension and folder-provider behavior require device testing.

## v0.5.8
Centered scan prompt, quick/detailed scan depth, no automatic cloud prefetch/playback, v2 result cache, candidate-only exact verification in quick mode, direct UIKit folder picker and immediate scope lease, read-only selected-file fallback, open-in-place setting. Unsigned build 14, English/Turkish. Real-device performance and folder access not yet verified.

User correction: v0.5.8 build 14 now defaults to automatic iCloud loading for visible previews and configured autoplay; persistent Settings toggle allows local-only review. Scan and speculative prefetch remain local. Earlier cancelled workflow superseded.

## v0.5.9
Revision-aware rolling swipe preview buffer, up to 10 cards, three concurrent requests, 40 MiB image budget, reduced window in Low Power Mode, high-quality-only cards, automatic cloud loading follows user setting. No cloud downloads during gallery scan. Build 15 unsigned; device QA pending. Phase 4 still unstarted: Face ID and share extension, 12 languages/RTL and final release checks. User approval required before publishing.

## v0.5.10
Swipe hot-path repair: group and marked-ID indices, cached review totals, off-main album/RAW lookup, cached UI mark eligibility plus final safety recheck, asynchronous display preparation, coalesced review/learning persistence. Build 16 unsigned. Device frame-time profiling and verification pending.

## v0.5.11
Screen-recording-driven transition repair: real next-card layer, revision-aware immediate preview promotion, opaque card, 160 ms outgoing animation and nonanimated commit, stable card dimensions, no stale image substitution. Build 17 unsigned. v0.5.10 successful; new device validation pending.

## v0.5.12
Native UIKit swipe motion layer: stable hosted card content, UIPanGestureRecognizer, velocity-aware UIViewPropertyAnimator, animation-completion commit and interruptible spring return. Preserves SwiftUI design, current/next previews, iCloud settings and final mark checks. Build 18 unsigned. Device animation QA pending.

## v0.5.13
Fix rolling preview starvation after memory eviction, expand bounded window to 16, separate transient eviction and real failure, request deadlines, release delivered callbacks/obsolete listeners, explicit hosting-controller teardown, anonymous copyable diagnostics. Build 19 unsigned. Sustained device test pending.

## v0.5.14
Separate album/RAW metadata from native swipe permissions and root rendering. Deferred cancellable lookup, immediate fallback label, preview cache readiness and live mark checks. Build 20 unsigned; device verification pending.

## v0.5.15
Persistent native swipe controller, control-touch pan arbitration, inline noninteractive video layer with play/pause, revision-keyed readiness, shorter exit and expanded anonymous gesture diagnostics. Full-screen native video controls preserved. Build 21 unsigned; device QA pending.

## Phase 4A — v0.6.0 build 22
Optional device-owner authentication on launch and after backgrounding (immediate, 1, 5 or 15 minutes). Lock changes require authentication. An opaque privacy window covers previews while enabled. File Studio and swipe diagnostics retired by request, including the audio workspace. Media Studio and contact exports remain. Physical-device checks pending for cancellation, relaunch, passcode fallback, timeout boundaries, sheets and switcher privacy. No store upload.
