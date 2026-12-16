# Dustlet v0.3.0 — Phase 1 / Media Intelligence

## English
- On-device photo similarity and best-shot ranking, with groups ordered together.
- Possible closed-eye, dark, overexposed, blurred, accidental, edited/cropped and duplicate-photo suggestions.
- Similar and possible duplicate video detection using three local frames and duration; not byte-exact matching.
- Live Photo to separate still photo; the original stays intact.
- Burst-group review and safe swipe cleanup.
- RAW/ProRAW review and original RAW file export.
- Verified empty personal-album removal, only with full Photos access.
- Swipe right to add media to an existing editable album; left to skip, never to delete.
- English and Turkish for new features. Other existing translations retained; full language audit reserved for phase 4.
- Unsigned iOS 18+ IPA. No TestFlight or App Store changes.

## Türkçe
- Cihaz üzerinde benzer fotoğraf analizi ve en iyi kare önerileri; benzer gruplar birlikte sıralanır.
- Olası kapalı göz, karanlık, aşırı pozlanmış, bulanık, yanlışlıkla çekilmiş, kırpılmış/düzenlenmiş ve mükerrer fotoğraf önerileri.
- Üç yerel video karesi ve süre üzerinden benzer/olası mükerrer video tespiti; birebir dosya eşitliği garantisi yoktur.
- Live Photo'dan ayrı bir durağan fotoğraf oluşturma; orijinal korunur.
- Seri çekim gruplarını inceleme ve güvenli kaydırma temizliği.
- RAW/ProRAW inceleme ve orijinal RAW dosyası dışa aktarma.
- Yalnızca tam galeri izniyle doğrulanmış boş kişisel albümleri kaldırma.
- Sağ kaydırmayla albüme ekleme, sol kaydırmayla geçme; fotoğraf silinmez.
- Yeni özellikler Türkçe ve İngilizce. Mevcut diğer çeviriler korunur; son fazda tam yerelleştirme.
- iOS 18+ unsigned IPA; TestFlight ve App Store değişikliği yok.

### Validation
Matching is heuristic and bounded. Cloud-only resources may be skipped during scans. User confirmation is mandatory for deletion. Device QA is required for Photos mutations and accuracy.
