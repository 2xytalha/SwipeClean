<div align="center">

# SwipeClean

**A cleaner photo library, one swipe at a time.**

Native iOS photo and video cleaner built with SwiftUI and PhotoKit.

[![iOS](https://img.shields.io/badge/iOS-17%2B-000000?logo=apple&logoColor=white)](https://www.apple.com/ios/)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-Native-F05138?logo=swift&logoColor=white)](https://developer.apple.com/swiftui/)
[![Version](https://img.shields.io/badge/version-0.2.0-00BFA6)](https://github.com/2xytalha/SwipeClean/releases)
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
- English and Turkish localization.
- Haptic feedback and a final deletion review.

## Download & install

**Requirements:** iPhone running iOS 17 or later, a compatible signing certificate and provisioning profile.

The builds are unsigned IPA files, not App Store distributions.

1. Open [Releases](https://github.com/2xytalha/SwipeClean/releases) and download the desired IPA. Alternatively, use the [latest successful build for v0.2.0](https://github.com/2xytalha/SwipeClean/actions/runs/48416541595) and download its artifact (GitHub login may be required; artifacts expire).
2. If downloaded as a ZIP, extract it in the Files app.
3. Import `SwipeClean-unsigned.ipa` into your preferred compatible signing tool, such as ESign or KawaSigner.
4. Sign with your own valid signing assets and install on your iPhone.
5. Grant Photos access. Full access allows full-library review; limited access shows only the selected items.

To update, use the same bundle identifier and compatible signing identity where possible. Back up important media and test deletion with nonessential items first.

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
