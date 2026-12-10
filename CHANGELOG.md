# Changelog

All notable changes to SwipeClean are documented here. / SwipeClean sürüm değişiklikleri.

## [0.4.1] — 2026-12-10

- Six new languages: Spanish, Brazilian Portuguese, French, Hindi, Indonesian and Russian.
- Rebuild navigation after language, appearance or icon changes without terminating the app or recreating the photo model.
- Four-column icon picker with selection indicator and eight colorways.
- Shared icon geometry and deterministic accent hue mapping for Ocean, Lavender, Amber, Rose, Emerald and Ruby.
- Home now shows cumulative estimated confirmed cleanup instead of pending deletion size; numeric zero and localized number formatting.

## [0.4.0] — 2026-12-10

- Compact swipe header and expanded media area; Settings moved into native tab bar.
- Compression moved between Undo and Full screen, only in Large files; removed redundant favorite button.
- Double-tap opens full-screen preview; swipe down at normal zoom to dismiss.
- Single complete usage guide replay; first-use guides remain separate.
- In-app language selection: Turkish, English, Simplified Chinese, Japanese, Arabic (RTL), German.
- Pearl icon and matching alternate colorways, using the same artwork; accent follows chosen icon.

## [0.3.1] — 2026-12-10

- Separate opaque full-screen Home and Swipe tutorials; replay each from Settings.
- Simplified media metadata: estimated size and available album names instead of dimensions or GPS coordinates.
- Compression only in Large files, with an explicit keep-original choice and safe deletion review.
- Faster long press and dedicated full-screen preview button.
- Ignore redundant favorite gestures, including downward swipes on non-favorites.
- Simplified swipe controls and a more compact deletion review button.

## [0.3.0] — 2026-12-10

- Native Home, Swipe and Statistics tabs; category-specific queues and album browsing.
- Local thumbnail analysis for similar photos, possible duplicates and blur; estimated large-file sizes.
- Four-direction swipe feedback, favorite management, preview zoom, swipe preferences and autoplay.
- First-launch and swipe guidance, accessible again in Settings.
- Cleanup history and estimated deleted/pending sizes.
- Photo/video compression creates a separate copy and never deletes originals.
- English and Turkish localization; real-device testing pending.

## [0.2.0] — 2026-12-10

### Added
- Gallery statistics accessible from the top-left toolbar button.
- Newest-first, oldest-first and random sorting with a saved preference.
- Developer information, website, GitHub link and version in Settings.
- Preloading and caching of upcoming photo previews.

### Improved
- Isolated swipe gesture state from the gallery dashboard.
- Cached filtered queues and reduced repeated full-library calculations.
- Animated card dismissal and velocity-aware swipe recognition.
- Background persistence of review decisions.
- Bottom-aligned in-app deletion confirmation with a cancel button.

### Türkçe
- Sol üst butona galeri istatistikleri eklendi.
- En yeni, en eski ve rastgele sıralama seçenekleri.
- Ayarlarda geliştirici, GitHub, web sitesi ve sürüm bilgisi.
- Görüntü ön yükleme, önbellek ve kaydırma optimizasyonları.
- Silme onayı ekranın altına taşındı.

Performance improvements are implemented; real-device frame-rate measurements are not yet available.

## [0.1.0] — 2026-12-10

### Initial release
- Native SwiftUI photo and video review with PhotoKit.
- Swipe left to mark for deletion, right to keep, and undo.
- Final review grid, individual restore and native iOS deletion confirmation.
- Video playback, media and month filters, favorite protection.
- Persistent local review progress, appearance settings, haptics.
- English and Turkish localization.
- Automated unsigned IPA build on GitHub Actions.

### Türkçe
- İlk native iOS sürümü: fotoğraf ve videolarda sağa/sola kaydırma.
- Geri alma, toplu silme öncesi inceleme ve iOS onayı.
- Video oynatma, medya ve ay filtreleri, favori koruması.
- İlerleme kaydı, tema seçenekleri, titreşim ve iki dil desteği.
- GitHub Actions ile otomatik IPA derleme.

[0.2.0]: https://github.com/2xytalha/SwipeClean/compare/v0.1.0...v0.2.0
[0.1.0]: https://github.com/2xytalha/SwipeClean/releases/tag/v0.1.0
