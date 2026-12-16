# Dustlet quality audit — before Phase 4

## Release policy
- User correction: complex phases can span 2–3 cohesive versions; completeness and reliability take precedence over squeezing all features into a single release.
- No Face ID, share extension, App Store or TestFlight work until repair items have been addressed and reviewed.
- Maintain English/Turkish for new changes; audit all 12 locales and RTL at the final stage.
- Keep actual build status separate from code implementation and physical-device validation.
- v0.5.0 commit ff552321b3a6a8e959c11df72d2d4f52ff5c8743 was queued at audit start. v0.4.0 was build-verified, not device-verified. The repair branch must not cancel the existing main build or publish a release automatically.

## Repair A — media analysis and review
- [x] Separate original-file SHA-256 verification from visual photo/video suggestions. Hash only eligible local single-resource assets with matching basic metadata; edited/RAW/Live Photo and inaccessible resources are excluded. This is a conservative subset, not exhaustive deduplication.
- [x] Add verified photo and video categories, grouped by hash.
- [x] Penalize suspected closed eyes in best-shot ranking.
- [x] More frequent scan progress, distinct photo/video/verification stages; cancellation propagated to worker and active hash request.
- [x] Invalidate stale results when media revisions or permissions change; do not claim empty results before a completed scan.
- [x] Initial repair A build 49770648692 succeeded.
- [x] Expanded repair A build 49772379089, attempt 4, succeeded; unsigned artifact uploaded.
- [ ] Validate all of the above with a real-device fixture library.
- [x] Added sparse long-range anchors and conservative same-aspect edit suggestions; still bounded and heuristic.
- [ ] Calibrate thresholds against diverse face, exposure and edited-copy samples; measure large-library performance.
- [x] Group review for similar photos, verified duplicate photos/videos and burst sets; protect favorites and require one unmarked member when marking from a group. Exact resource size shown for verified copies.
- [x] Persist a designated surviving member for grouped deletion decisions and block marking it from other queues; final deletion revalidates keeper availability and exact reviewed IDs. Stale/legacy marked snapshots return to review. Captured verified resource sizes retained for accounting.
- [ ] Verify group marking, subsequent general swipe/delete behavior and storage accounting on device.
- [x] RAW actions available without prior scan, metadata and actual exported size, rendered JPEG/HEIC copy and explicit saving; burst group review.
- [ ] Verify RAW/ProRAW rendering, Live Photo still output orientation/metadata, and group UX on real device.

## Repair B — media tools and personal intelligence
- [x] Implemented H.264 target bitrate budget and bounded retries, no time truncation, reject duration mismatch/missing audio/video track. Stereo AAC mix; HDR and original track layout not guaranteed. Build 49789209677 succeeded after two compiler fixes; device testing pending.
- [ ] Verify orientation, audio fidelity, duration tolerance and bitrate behavior on real devices.
- [x] Target-video longest edge now controls encoding; comparison shows actual dimensions and nominal FPS. Hide irrelevant photo quality for video-only selection.
- [ ] Validate output resolution/FPS, portrait/HDR and variable frame rates.
- [x] Added shared preview zoom, before/after players, selected-range playback and start/end/frame previews, decimal-second display, individual copy saving.
- [ ] Validate playback, synchronization, frame accuracy, UI at large Dynamic Type; zoom is preview-resolution only.
- [x] Photo worker cancellation propagates; downsample output previews and cap image size to source dimensions.
- [ ] Validate GIF playback/output, HEIC/PNG fidelity, metadata handling, memory limits, cancellation and temporary file cleanup.
- [ ] Validate multiple saved rules, reference search scope, learning reset/undo and storage-goal recommendations.

## Repair C — People, Life, Files
- [x] Complementary phone/email union with label preservation when remaining vCard-visible fields match; preview, same-container and unified-contact checks, group membership union, encrypted pre-change backup. Build 49790782465 succeeded; device QA pending.
- [ ] Verify account-specific fields and linked records on device; block unresolved conflicts, do not claim exhaustive merge.
- [x] Explicit compact, Türkiye +90 and US/Canada +1 formatting, preview and confirmation; ambiguous and extension-bearing numbers unchanged.
- [ ] Device validation; broader international numbering coverage remains limited.
- [x] Portable vCard archive: PBKDF2-HMAC-SHA256 600,000 rounds, random 16-byte salt, authenticated version header, AES-256-GCM; export/share, password unlock, import count/name preview, explicit restore, local archive deletion.
- [ ] Verify correct/wrong password, tamper detection, cross-device transfer, large archive performance and restoration fidelity.
- [x] Contact removal, phone formatting and merge re-fetch records and compare displayed vCard snapshots; explicit formatting confirmation and full-access check; restore refreshes existing records.
- [ ] Device-test stale records, linked accounts, group membership, large contact lists and permissions; vCard is not a complete account backup.
- [x] Review editable recurring event occurrences with explicit occurrence-only deletion, occurrence identity and fresh metadata checks; one occurrence per series per operation. Invited events remain excluded. Duplicate review requires a surviving match. Date-only reminders become overdue after local due-day end, with due-calendar timezone resolution and fresh snapshot checks; recurring reminders remain excluded.
- [ ] Validate EventKit recurring occurrence IDs, calendar providers, all-day dates, DST and permissions on device.
- [x] Folder access lease retained during scan, deletion and audio editing; incomplete scans and cancellation shown. Fresh file metadata and original scanned hashes checked for both retained and removed copy under coordinated access, across all file filters. Permanent deletion warning retained.
- [ ] Validate Files/iCloud/third-party providers, moved files and failed coordination on device.
- [x] Original/selected-range/output playback, duration and byte display, cancellable trim, output duration and audio-track validation, cleanup of failed files.
- [ ] Validate audio formats, range accuracy, cancellation and export on device.

## Cross-cutting
- v0.5.4 build 49795277637 succeeded. v0.5.5 build 11 adds photo change observation, revision revalidation, cross-queue keeper constraints, confirmation-list consistency, preview memory cap, background scan cancellation and swipe accessibility actions. New build/device QA pending.
- [x] Shared brand surfaces, headers and tiles, five-tab Home/Clean/Tools/Activity/Settings navigation, six-page onboarding and separate gesture guide; accessible grid sizing and reduced-motion press feedback. v0.5.6 build pending.
- [ ] Device-check navigation, onboarding, all module layouts, animation, large text and VoiceOver. Localized system permission prompts and 12-language audit remain final-phase work.
- [x] Added docs/dustlet-device-checklist.md for real-device regression; actual execution pending.
- [x] Added 14 pure Swift assertions for keeper selection, final deletion safeguards and revision snapshots in IPA workflow. CI run 49796592033 passed all assertions. No simulator required.
- [ ] Broaden automated tests to archive crypto, date-only deadlines, formatting, file providers and output validation.
- [ ] Final Phase 4 only after repair review: Face ID and share-extension tools, full localization, signing/release readiness.

## User feedback checkpoint — v0.5.7
- [x] One shared gallery scan per session/library snapshot; category changes and favorites no longer cancel or restart it. Completed results cached locally with revision validation; changed assets are discarded from results, manual refresh updates the library. In-app navigation does not stop work; iOS may suspend work outside the app.
- [x] Scan choice offers all-media swiping or waiting for the requested category; compact progress while swiping.
- [x] Colored categorized filter sheet, active selection and counts, sort/month controls.
- [x] Native folder document picker, explicit folder read/scope validation, automatic scan after selection. Device/provider test pending.
- [x] Remove duplicate home title; indigo wordmark dot. Replace uncommon Turkish duplicate terminology with kopya/birebir aynı.
- [ ] Verify on physical device: category switching, favorite changes, restart/cache, concurrent swipe, folder picker On My iPhone/iCloud Drive and third-party providers, all filters, home/wordmark and Turkish terminology. Build pending.

## v0.5.8 — Large gallery and folder feedback
- [x] Centered native alert instead of action sheet for continuing swipe during scan.
- [x] Default quick scan uses 192px previews, perceptual hash and lightweight quality heuristics, skips per-image Vision and eye landmarks, filters video candidates by duration and hashes only suspected duplicate resources. Detailed scan retains previous 384px Vision and broader verification; closed eyes and edited-copy categories explicitly require it. Both disallow PhotoKit network access. Cache version bumped to record scan depth.
- [x] Disable network for automatic thumbnail preheating and playback. Explicit iCloud load/play actions remain available. Optimize hash string conversion and avoid repeated category counts on unchanged reloads.
- [x] Present native document picker directly from UIKit, retain selected security scope inside delegate, add open-in-place Info.plist setting. Add read-only individual file selection fallback (up to 500 items); no deletion/audio editing in fallback mode.
- [ ] Benchmark 20,000-item library on device; measure time, memory, unavailable local previews, candidate recall. No speed multiplier claimed.
- [ ] Confirm folder selection callback and access on user's signed IPA, On My iPhone/iCloud Drive/provider folders. If still blocked collect provider, signer, exact UI and error. Do not bypass sandbox.

- User correction before build 14: visible iCloud preview/autoplay network access is default-on, configurable in Settings. Keep background scan and speculative prefetch local-only. Verify ON/OFF/manual loading on cloud-only library.

## v0.5.9 — Swipe responsiveness and phase readiness
- v0.5.8 revised build 49810546547 succeeded; user reports overall experience is good, with delayed low-quality-to-final swipe transitions remaining.
- [x] Bounded rolling buffer: up to ten current/upcoming preview cards (four in Low Power Mode), three concurrent PhotoKit requests, 40 MiB decoded-image budget with visible-card priority, memory warning trim, cancellation of obsolete requests, revision-aware keys, shared visible/prefetch requests. Final-quality card previews only. Cloud previews follow the existing default-on preference; scans remain local-only. The buffer is memory-only; PhotoKit may cache downloaded previews itself.
- [ ] Validate on device: fast swipes, iCloud latency, settings ON/OFF, memory/thermal behavior, undo and external edits. Do not claim zero waiting or exact speedup.
- Phase review: all 42 selected Phase 1–3 feature areas have initial implementations and repair checkpoints. They are not all exhaustively device-tested; matching, contact/account fields, recurring reminders, file-provider fallback, HDR and output limits remain documented. Only the two originally selected Phase 4 feature areas (Face ID app lock and share-sheet compression/privacy extension) have no implementation yet. Final 12-language/RTL audit and real-device regression still required. Do not publish App Store/TestFlight before user approval.

## v0.5.10 — Swipe hot-path repair
- User reports continuing stutter even on fast internet; do not attribute it solely to network. Source-level identified costs: synchronous PhotoKit resource/album lookups during card rendering, repeated full-group/decision scans, synchronous learning serialization, lazy image decoding, repeated aggregate counts. Moved metadata work to utility task, indexed group membership and marked IDs, cached aggregates, coalesced persistence with lifecycle flush, asynchronously prepared display images. Final marking still revalidates permissions/group safety; no change to deletion confirmation. No device frame-time measurement yet; build and device verification pending. Phase 4 remains unstarted.

## v0.5.11 — Recorded swipe transition regression
- v0.5.10 build 49826315081 succeeded. User's 10.47-second screen recording shows the outgoing card leaving an empty stack, and intermittent visible blank intervals, including around 2.0–2.6 and 7.9–8.6 seconds. The recording is 30 fps; it cannot establish native render frame rate or isolate all causes.
- [x] Mount the next asset as a passive real card underneath the current card, using the shared rolling preview buffer; no autoplay, gestures, or accessibility actions on the passive card. The promoted card reads its own revision-keyed cached image immediately. Current card background is opaque; no stale photo is substituted for another asset.
- [x] Replace completion-driven reset with a bounded 160 ms exit and nonanimated decision commit; do not reset outgoing offset on successful promotion. Cancel pending exit when deck disappears, preserve current-asset and deletion checks. Keep layout height stable by placing conditional actions inside the card overlay. Existing 10-card buffer and default-on iCloud preference remain.
- [ ] Validate actual rapid swipe cadence, slow/missing preview fallback, favorites, undo, video/RAW and Reduce Motion on device. Cache misses can still require waiting. Phase 4 not started.

## v0.5.12 — Native swipe motion
- v0.5.11 build 49854334358 succeeded. User's 13.37 s, 30 fps recording shows improved continuity, but outgoing card sometimes remains partially onscreen (roughly 7.0–7.7 s and 10.7–11.3 s). Recording does not measure native FPS or prove a specific performance bottleneck.
- [x] Replace SwiftUI per-pan state-driven card transforms and Task.sleep exit timer with UIPanGestureRecognizer, UIView transforms, and UIViewPropertyAnimator completion. SwiftUI retains existing appearance, preview, controls and state. Native gesture feedback caches symbols/eligibility during each drag; final model action still revalidates. Interruptible spring return, velocity-adjusted exit, passive next card and revision-aware preview buffer retained. No changes to data formats or iCloud preference.
- [ ] Build and real-device validation: drag tracking, fast swipes, interrupted gestures, video, favorite/undo, double tap, RTL/reverse direction, accessibility, Reduce Motion and deletion safety. No measured FPS claim; Phase 4 remains blocked by swipe QA.

## v0.5.13 — Sustained swipe throughput
- User reports the first 10–15 cards are smooth, then stutter. Identified a concrete buffer bug: memory-evicted images were permanently treated as failed until leaving the window. Separate eviction state and reset it on window advancement; prioritize near cards. Window 16, maximum five requests and 64 MiB decoded cache budget (Low Power Mode: four/two). Use non-caching PhotoKit manager plus bounded owned buffer. Final images only; network preference retained.
- Release callbacks after delivery, retire listeners outside current window, explicitly dismantle hosted card and closures. Twelve-second request deadline prevents stuck slots. Add optional anonymous clipboard report (cache hits/misses, pending requests, memory warnings, motion callback gaps). Callback timing is not a GPU FPS measurement.
- [ ] Build verification and continuous 50–100 swipe test. Report is necessary if issue persists; no measured claim of resolution. Phase 4 not started.

## v0.5.14 — Decouple metadata from swipe eligibility
- User reports sustained swipe improved in v0.5.13, but fast swipes feel blocked until the source album label appears. Source metadata and RAW state previously invalidated the hosted card root, and cached deletion eligibility was initialized in the same task.
- [x] Move source/RAW lookup and display state into a hosted child, independent of gesture root updates. Show source fallback immediately, defer optional lookup 250ms and cancel obsolete work. Remove task-initialized markAllowed state. Compute eligibility from actual current preview readiness (including matching revision cache) and current model safety; final checks retained. No album metadata required for keep/delete. Unseen/unavailable previews still cannot be marked for deletion.
- [ ] Verify fast successive swipes, RAW actions, album label, manual cloud load, favorite/group protection and build/device behavior. No Phase 4 changes.

## v0.5.15 — Gesture recognition and controller reuse
- v0.5.14 CI run 49915401399 succeeded. User reports missed first swipes on some videos, Live Photos, protected items and later on ordinary photos. 16.53-second screen recording shows pauses, but has no touch markers; exact ignored-touch timing cannot be established from it alone.
- [x] Remove blanket UIControl rejection for the card pan. Pan cancellation of control touches occurs only when a drag actually recognizes; retain normal taps. Permit descendant tap recognizers to coexist. Inline video uses a noninteractive AVPlayerLayer with play/pause; full-screen video retains native playback controls. Reuse the same native gesture controller across card promotions, reset only asset-specific content and readiness, and shorten horizontal exit to 120–220 ms. Final mark safety and asset identity checks remain. Extend anonymous diagnostics with starts, cancellations, short gestures, permission/transition blocks, commits and controller creations.
- [ ] Verify 50–100 fast consecutive swipes on physical device, including video play/pause, Live Photo actions, protected photos, reverse direction, double tap and undo. Intentional protected-delete/preview-unavailable blocks remain. No device performance guarantee; Phase 4 not started.
