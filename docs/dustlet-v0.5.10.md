# Dustlet v0.5.10 — Swipe performance

## English
- Move album and RAW metadata lookup off the UI thread; avoid repeating PhotoKit resource queries on drag updates.
- Index protected groups and marked identifiers, cache review totals, preserve final deletion safety checks.
- Prepare images for display asynchronously and coalesce local decision/learning saves; flush on background.
- Keep existing preview buffer and iCloud settings. Actual performance depends on device and library; build/device verification pending.

## Türkçe
- Albüm ve RAW sorguları arayüz iş parçacığından ayrıldı; sürükleme sırasında tekrar eden sorgular azaltıldı.
- Grup koruması ve işaretli öğeler indekslendi; sayaçlar önceden hesaplanıyor. Son silme güvenliği korunur.
- Görüntüler ekrana verilmeden asenkron hazırlanır; karar ve öğrenme kayıtları birleştirilerek yazılır, arka plana geçerken kaydedilir.
- Önizleme tamponu ve iCloud ayarları korunur. Gerçek cihaz performansı ve derleme doğrulaması gerekli.
