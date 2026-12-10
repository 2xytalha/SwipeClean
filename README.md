<div align="center">

# SwipeClean

**A cleaner photo library, one swipe at a time.**

Native iOS photo and video cleaner built with SwiftUI and PhotoKit.

[![iOS](https://img.shields.io/badge/iOS-17%2B-000000?logo=apple&logoColor=white)](https://www.apple.com/ios/)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-Native-F05138?logo=swift&logoColor=white)](https://developer.apple.com/swiftui/)
[![Version](https://img.shields.io/badge/version-0.4.1-00BFA6)](https://github.com/2xytalha/SwipeClean/releases)
[![Build](https://github.com/2xytalha/SwipeClean/actions/workflows/build-ipa.yml/badge.svg)](https://github.com/2xytalha/SwipeClean/actions/workflows/build-ipa.yml)

[Download](https://github.com/2xytalha/SwipeClean/releases) · [Changelog](CHANGELOG.md) · [Türkçe](README.tr.md)

</div>

## Overview

SwipeClean helps you review your iPhone photo library without the hassle of selecting every unwanted item individually. Swipe through photos and videos, keep the memories you love, and review unwanted media before deleting it.

No accounts, subscriptions, advertisements or analytics.

## How it works

| Gesture | Action |
| :--- | :--- |
| ← Swipe left | Mark an item for deletion |
| Swipe right → | Keep the item |
| ↑ Swipe up | Add to favorites |
| ↓ Swipe down | Remove from favorites |
| Double-tap | Open full-screen preview |
| Swipe down in full screen | Close at normal zoom |
| ↶ Undo | Reverse the last decision |
| Review | Inspect and restore marked items |
| Delete | Confirm the selected items using the native iOS prompt |

Nothing is deleted merely by swiping. Deleted media goes to the **Recently Deleted** album in Photos. To reclaim storage immediately, permanently delete the items there.

## Features

- Native SwiftUI interface with Liquid Glass controls on iOS 26 and later.
- Photo and video previews with video playback.
- Filters for photos, videos, screenshots and months.
- Newest first, oldest first and random review order.
- Review progress saved locally between sessions.
- Gallery statistics and progress overview.
- Favorite photo protection, enabled by default.
- Image caching and preloading for large libraries.
- System, light and dark appearance.
- 12 languages with in-app selection and Arabic right-to-left layout.
- Smart cleaning categories: similar photos, possible duplicates, blurry photos, large files, screenshots and screen recordings.
- Album and month browsing, cleanup history and cumulative estimated deleted size.
- Large-file compression with quality options and a separate saved copy; original deletion remains optional and requires confirmation.
- Eight matching icon and accent themes in a four-column picker: Pearl, Ocean, Lavender, Graphite, Amber, Rose, Emerald and Ruby.
- Language and theme changes refresh the interface without terminating the app.
- Replayable usage guide.
- Haptic feedback and a final deletion review.

## Languages

Turkish, English, Simplified Chinese, Japanese, Arabic, German, Spanish, Brazilian Portuguese, French, Hindi, Indonesian and Russian.

Smart scan results and storage savings are estimates, not guaranteed duplicates or measured free disk space. Cloud-only items may be skipped. Compression may not preserve all metadata. Alternate icons may depend on the signing method.

## Sideloading

SwipeClean is available for iPhone running iOS 17 or later. You can sideload it with [AltStore Classic](https://altstore.io/) or [SideStore](https://sidestore.io/).

### Add the source (recommended)

Add the SwipeClean source in AltStore Classic or SideStore to browse the app and receive updates when new versions are added to the source:

```text
https://raw.githubusercontent.com/2xytalha/SwipeClean/main/sideload/source.json
```

### Install the IPA manually

1. Download `SwipeClean-v<version>-unsigned.ipa` from [Releases](https://github.com/2xytalha/SwipeClean/releases) on your iPhone.
2. Open AltStore Classic or SideStore, tap **+** in **My Apps**, and select the downloaded IPA.
3. If you already have a valid signing certificate and compatible provisioning profile, you can instead sign the IPA yourself and install it.

The IPA is unsigned and must be signed before installation. Grant Photos access after opening SwipeClean. Full access is needed to review the entire library.

To preserve review progress when updating, keep the same bundle identifier and compatible signing identity. Test deletion with nonessential items first.

## Build from source

The project uses XcodeGen. On macOS with Xcode 26 installed:

```bash
git clone https://github.com/2xytalha/SwipeClean.git
cd SwipeClean
brew install xcodegen
swift scripts/generate-icon.swift
xcodegen generate
open SwipeClean.xcodeproj
```

Choose your signing team in Xcode to run on a physical device. The included [GitHub Actions workflow](.github/workflows/build-ipa.yml) builds and packages an unsigned IPA automatically. See [BUILD.md](BUILD.md) for more details.

## Privacy

SwipeClean processes photo-library data on your device and stores review decisions locally. It does not operate a backend or upload your photos to a SwipeClean service. Previews of iCloud-only media may be downloaded through Apple's Photos framework.

## Feedback

Report bugs or suggest improvements through [GitHub Issues](https://github.com/2xytalha/SwipeClean/issues). Please include your iOS version, SwipeClean version and steps to reproduce. Avoid sharing private photos or signing credentials.

## Developer

**Talha Ateş**

[GitHub](https://github.com/2xytalha) · [Website](https://talhaates.qd.je)

---

<div align="center">Made for iPhone. Keep what matters.</div>
