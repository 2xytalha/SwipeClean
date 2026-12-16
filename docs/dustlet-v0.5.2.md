# Dustlet v0.5.2 — Media Studio repair checkpoint

## English
- Target video size now uses bitrate budgeting and up to three encoding attempts, retaining full duration and requiring a video track and audio when present in source. Actual target size is best effort; H.264 and stereo AAC are used, not original HDR/audio track preservation.
- Compare actual before/after dimensions and nominal frame rate, shared preview zoom, and side-by-side video playback.
- Preview trim/GIF range and selected video frame before export; decimal time display.
- Save individual copies, hide irrelevant image-quality settings, propagate photo processing cancellation.
- Includes the previous gallery repair. No originals deleted, English/Turkish, unsigned iOS 18+.
- Build and real-device QA required; remaining items tracked in quality audit.

## Türkçe
- Hedef video boyutu bit hızı hesabı ve en fazla üç kodlama denemesiyle belirlenir; süre korunur, video kanalı ve kaynakta varsa ses kanalı kontrol edilir. Hedef boyut garantisi yoktur; H.264 ve stereo AAC kullanılır, HDR ve orijinal ses kanalları korunmayabilir.
- Önce/sonra gerçek çözünürlük, nominal FPS, ortak önizleme yakınlaştırması ve yan yana video oynatma.
- Kesme/GIF aralığı ve seçili video karesini önizleme, ondalıklı saniye gösterimi.
- Tek tek kopya kaydetme, gereksiz fotoğraf kalite ayarlarını gizleme ve fotoğraf işleme iptalini iletme.
- Önceki galeri düzeltmeleri dahil. Orijinaller silinmez, Türkçe/İngilizce, iOS 18+ unsigned.
- Derleme ve cihaz testleri gerekli; kalan maddeler kalite denetiminde.
