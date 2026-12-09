# SwipeClean — Build & installation

Native SwiftUI photo/video review for iOS 17+; Liquid Glass controls on iOS 26+.
No account, server, analytics or advertising. PhotoKit may download iCloud previews via Apple.

## iPhone installation
Published versions are available from [GitHub Releases](https://github.com/2xytalha/SwipeClean/releases). For development builds, follow these steps:
1. Open the repository's Actions tab, choose Build iOS IPA, then Run workflow on main (or open the automatically triggered run).
2. When green, download the SwipeClean-unsigned artifact. Unzip the outer ZIP in Files.
3. Import SwipeClean-unsigned.ipa into AltStore Classic or SideStore via My Apps > +, or sign using your own valid certificate and compatible provisioning profile and install.
4. Grant full Photos access for full-library review. A limited grant only shows selected assets.
5. Left marks for deletion, right keeps, undo reverses the last decision. Review the queue before confirming the native iOS delete prompt.

The IPA is unsigned and is not installable without compatible signing. Bundle ID com.talha.swipeclean may need to be changed during signing to match your profile. Never commit your certificate, password or profile.
Deleted items generally remain in Recently Deleted until permanently deleted via Photos.

## Development
On macOS with Xcode 26 and XcodeGen: run `swift scripts/generate-icon.swift`, `xcodegen generate`, then open SwipeClean.xcodeproj. CI does this automatically.
The app saves review decisions locally using UserDefaults. Starting with v0.2.0, it also saves the selected review order. Resetting review progress does not delete media.
Before relying on the app, test with disposable photos/videos: full and limited permissions, swipe, undo, video playback, review restore, cancellation of iOS confirmation, confirmed deletion, iCloud preview, theme and relaunch.
