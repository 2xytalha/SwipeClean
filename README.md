<div align="center">

<img src="docs/assets/banner.svg" alt="SwipeClean" width="100%">

**A cleaner photo library, one swipe at a time.**

Native iOS photo and video cleaner built with SwiftUI and PhotoKit.

[![iOS](https://img.shields.io/badge/iOS-17%2B-000000?logo=apple&logoColor=white)](https://www.apple.com/ios/)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-Native-F05138?logo=swift&logoColor=white)](https://developer.apple.com/swiftui/)
[![Version](https://img.shields.io/github/v/release/2xytalha/SwipeClean?color=008f7a&label=release)](https://github.com/2xytalha/SwipeClean/releases)
[![Build](https://github.com/2xytalha/SwipeClean/actions/workflows/build-ipa.yml/badge.svg)](https://github.com/2xytalha/SwipeClean/actions/workflows/build-ipa.yml)

[**Download IPA**](https://github.com/2xytalha/SwipeClean/releases/latest) · [Changelog](CHANGELOG.md) · [Türkçe](README.tr.md)

</div>

## Overview

SwipeClean helps you review your iPhone photo library without the hassle of selecting every unwanted item individually. Swipe through photos and videos, keep the memories you love, and review unwanted media before deleting it.

**Free to use, without accounts, subscriptions, advertisements or analytics.**

| 4 swipe directions | 8 icon themes | 12 languages |
| :---: | :---: | :---: |
| Keep, delete & manage favorites | Match your icon and accent | Switch inside the app |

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

| | |
| :--- | :--- |
| **Swipe & review** <br> Four directions, undo, photo and video playback, full-screen preview, haptics and a final deletion review. | **Smart cleaning** <br> Similar photos, possible duplicates, blurry photos, large files, screenshots and screen recordings. |
| **Your library, your way** <br> Albums, months, media filters, newest/oldest/random order and saved review progress. | **Storage insights** <br> Cleanup history, gallery statistics, estimated cumulative deleted size and large-file compression. |
| **Made for iPhone** <br> Native SwiftUI, Liquid Glass on iOS 26+, image preloading, system/light/dark appearance. | **Make it yours** <br> Eight matching icon and accent themes, 12 languages, Arabic RTL and a replayable guide. |

Favorites are protected by default. Compression saves a separate copy and never deletes an original without confirmation.

### Eight color themes

`Pearl` · `Ocean` · `Lavender` · `Graphite` · `Amber` · `Rose` · `Emerald` · `Ruby`

Language and theme changes refresh the interface without terminating the app.

## Languages

| | | |
| :--- | :--- | :--- |
| 🇹🇷 Türkçe | 🇬🇧 English | 🇨🇳 简体中文 |
| 🇯🇵 日本語 | 🇸🇦 العربية | 🇩🇪 Deutsch |
| 🇪🇸 Español | 🇧🇷 Português (Brasil) | 🇫🇷 Français |
| 🇮🇳 हिन्दी | 🇮🇩 Bahasa Indonesia | 🇷🇺 Русский |

Smart scan results and storage savings are estimates, not guaranteed duplicates or measured free disk space. Cloud-only items may be skipped. Compression may not preserve all metadata. Alternate icons may depend on the signing method.

## Sideloading

SwipeClean is available for iPhone running iOS 17 or later. You can sideload it with [AltStore Classic](https://altstore.io/) or [SideStore](https://sidestore.io/).

### Add the source (recommended)

In AltStore Classic or SideStore, open **Sources → +** and add the shared **2xytalha** source URL. Browse SwipeClean, Nurturia and future registered apps in one place; newly published IPA releases are added automatically to the catalog.

```text
https://raw.githubusercontent.com/2xytalha/my-webpage/main/sideload/source.json
```

[Shared source file](https://raw.githubusercontent.com/2xytalha/my-webpage/main/sideload/source.json) · [Catalog information](https://github.com/2xytalha/my-webpage/tree/main/sideload)

If you already added the old SwipeClean-only source, you can remove that source when switching; there is no need to uninstall the app. This source is for AltStore Classic and SideStore, not AltStore PAL.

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
