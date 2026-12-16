# Dustlet development — source of truth

- Bundle ID: com.talhaates.dustlet. iOS 18+. Soft Indigo / Dust D.
- No legacy migration; old SwipeClean releases retained.
- One substantial version per phase, no incremental public releases. Group changes into one commit where practical.
- English and Turkish during phases 1–3; retain existing translations, finish all 12 languages and RTL QA in phase 4.
- Unsigned device IPA only; no simulator, Apple Distribution, TestFlight or App Store setup until phase 4.
- Prereleases use dustlet-v tags; never replace old artifacts or change the old SwipeClean latest release.
- Do not claim successful build or real-device testing until verified. No automated destructive operations.
- Record each phase's implemented features, limitations and QA here to reduce chat context.

## Phase 1 — v0.3.0
Implemented initial versions of all 12 selected features: Vision similarity, best shot, possible closed eyes, exposure, accidental shots, edited-copy suggestions, similar/possible duplicate videos, still copy from Live Photo, burst groups, RAW review/export, empty-album removal, swipe into albums.
Local image/video comparisons are bounded, heuristics may miss or misclassify. Album deletion requires full permission and revalidation. Live Photo conversion saves a new still, original kept. On-device validation pending.

## Phase 2 — v0.4.0
Implemented first versions of all 10 Media Studio tools: batch photo and video compression, per-item target size (best effort), JPEG/PNG/HEIC, resolution/FPS conversion, trim, GIF (10 seconds/640px), frame extraction, batch photo resize, before/after comparison. Batch limit 20. Outputs are new files, explicit save only. Local learning (opt-in), personalized category suggestions, estimated storage target, one editable persisted smart rule, reference search (up to 1,500 recent local images, 100 results). No automatic deletion. English/Turkish added; device QA and build verification pending.

## Phase 3 — v0.5.0
People (8), Calendar/Reminders (4), Files/Audio (3). Pending.

## Phase 4 — v1.0.0
Face ID, share extension, performance, accessibility, all 12 locales, final QA, and only then Apple/App Store workflows. Pending.
