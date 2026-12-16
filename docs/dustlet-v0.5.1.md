# Dustlet v0.5.1 — Media reliability repair

## English
- Separate SHA-256 verified duplicate photo and video categories from visual suggestions. Eligible local, unedited single-resource media only; not exhaustive.
- Cancelable three-stage scan with progress, revision-based invalidation, and explicit rescan states.
- Best-shot ranking now penalizes suspected closed eyes; bounded additional feature-print matching.
- No automatic deletion. Unsigned iOS 18+ test build; English and Turkish. No new phase.

## Türkçe
- Görsel önerilerden ayrı SHA-256 ile doğrulanmış mükerrer fotoğraf ve video kategorileri. Uygun yerel, düzenlenmemiş tek kaynaklı medya ile sınırlı; tüm kopyalar garanti edilmez.
- İptal edilebilir üç aşamalı tarama, ilerleme bilgisi ve galeri değiştiğinde yeniden tarama.
- En iyi kare sıralamasında olası kapalı göz cezası ve sınırlı ek benzerlik karşılaştırması.
- Otomatik silme yok. Türkçe/İngilizce, iOS 18+ unsigned test sürümü. Yeni faz yok.

- Additional repair: grouped comparison/marking for similar photos, verified duplicates and bursts; RAW metadata, original size after export and rendered JPEG/HEIC copies; sparse long-range matching and possible same-aspect edits.
- Ek düzeltme: benzer fotoğraf, doğrulanmış mükerrer ve seri çekim gruplarında inceleme; RAW bilgileri, dışa aktarma sonrası gerçek boyut ve JPEG/HEIC kopyası; sınırlı uzun mesafeli benzerlik ve aynı oranlı düzenleme önerileri.

Build and real-device QA required for the expanded repair.
