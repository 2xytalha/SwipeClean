# Dustlet real-device regression checklist
Use a disposable test library, test contacts, a test calendar and a copied folder. Do not use irreplaceable personal data. Each item requires expected behavior and observed result; successful builds do not count as device tests.

## Photo review and permissions
- [ ] Full, limited, denied, and revoked access. Verify no hidden items can be marked or deleted.
- [ ] Mark a photo, edit it in Photos, return. It must return to review and not be deleted from stale decisions.
- [ ] Mark a duplicate group except keeper; switch to All media and try marking keeper; restart app and try again. Keeper must remain protected.
- [ ] Remove keeper externally or revoke access; final deletion must abort. Restore all marks to release keeper.
- [ ] Change pending list during confirmation. It must require fresh review.
- [ ] Favorite protection on/off, synced read-only photos, undo and reset; iOS confirmation cancel; Recently Deleted.
- [ ] Burst sets, RAW/ProRAW, Live Photos, mixed photo/video, iCloud-only unavailable; verify original preservation and correct orientation.
- [ ] Scan cancel, background/foreground, external changes, large library memory and performance; compare visual guesses with exact copies.

## Studio and personal intelligence
- [ ] Photo compression, PNG alpha, HEIC, portrait/HDR, output orientation, metadata and source preservation.
- [ ] Target video bitrate and full duration/audio, tiny targets, long clips, variable FPS, cancellation and low disk space.
- [ ] Trim/GIF/frame range accuracy, preview, comparison zoom and playback, individual/batch save, sharing and temporary cleanup.
- [ ] Learning opt-in, undo/reset, multiple rules, reference search unavailable assets, target-plan scope and favorites.

## People
- [ ] Full/limited/denied permissions, stale records, conflicting fields, different accounts, linked contacts and group membership.
- [ ] Phone formatting preview, extension preservation, country code choices, user cancellation.
- [ ] Local and portable archive, correct/wrong password, tampering, cross-device restore, existing exact match skip, deletion of archives.

## Calendar / reminders
- [ ] Single and recurring event occurrence removal; verify later occurrences survive, duplicate keeper, stale changes and denied access.
- [ ] All-day and date-only tasks, DST, different time zones, completed and overdue tasks, recurring reminders excluded.

## Files / audio
- [ ] On My iPhone, iCloud Drive, third-party providers, denied/revoked permission, moved or modified files, incomplete scan.
- [ ] Exact duplicate keeper across filters; change retained and removed copy; both must be revalidated. Permanent removal confirmation.
- [ ] Audio range preview, cancellation, valid M4A duration and output share, original unchanged.

## UI
- [ ] English/Turkish, light/dark/system, Dynamic Type, VoiceOver, Reduce Motion, interruptions, navigation and onboarding.
- [ ] Final phase: all 12 locales including RTL, Face ID, extension, distribution readiness.
