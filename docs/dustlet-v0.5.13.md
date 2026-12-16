# Dustlet v0.5.13 — Sustained swipe throughput

## English
- Fix buffer starvation after eviction; prioritize the closest cards and refill on advancement. Up to 16 previews, five concurrent requests, 64 MiB decoded cache budget. Low Power Mode uses four cards and two requests.
- Release obsolete listeners, delivered callbacks and outgoing hosting controllers. Timeout stalled requests after 12 seconds.
- Optional anonymous swipe performance report in Settings; no image names or identifiers. Motion callback cadence is not native GPU FPS. iCloud preference and deletion safeguards remain unchanged.
- Build/device validation pending.

## Türkçe
- Tampon boşaldığında yeniden doldurma sorunu düzeltildi. En yakın kartlar öncelikli; 16 önizleme, beş eşzamanlı istek, 64 MiB görüntü tamponu. Düşük Güç Modu dört kart ve iki istek kullanır.
- Eski kartların abonelikleri ve görünüm denetleyicileri temizlenir. Takılan istekler 12 saniye sonra sonlandırılır.
- Ayarlar'da anonim performans raporu kopyalanabilir. Fotoğraf bilgisi içermez. Hareket zamanlaması gerçek GPU FPS ölçümü değildir. iCloud tercihi ve silme güvenliği korunur.
- Derleme ve cihaz testi gerekli.
