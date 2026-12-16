# Dustlet v0.5.11 — Swipe transition repair

## English
- The next photo is rendered underneath the current card before swiping; it is passive and never plays video automatically.
- Promote the next card using its own ready preview, avoid the outgoing-card snapback, and keep the controls at a stable height.
- Use a short 160 ms exit animation and a nonanimated decision commit. Preserve all marking safeguards and the existing iCloud preference.
- Missing or unavailable previews may still take time. Build and physical-device validation pending.

## Türkçe
- Sıradaki fotoğraf mevcut kartın arkasında gerçekten hazırlanır; arka kart etkileşimsizdir ve otomatik video oynatmaz.
- Yeni kart kendi hazır önizlemesiyle açılır, eski kart geri sıçramaz ve kontroller sabit yükseklikte kalır.
- 160 ms çıkış animasyonu ve animasyonsuz karar geçişi. İşaretleme güvenliği ve iCloud tercihi korunur.
- Eksik veya erişilemeyen önizlemeler yine bekleme gerektirebilir. Derleme ve cihaz testi gerekli.
