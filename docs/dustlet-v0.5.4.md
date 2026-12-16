# Dustlet v0.5.4 — Calendar, Files and Audio reliability

## English
- Editable recurring calendar events can be reviewed and removed one occurrence at a time; future series events are retained. Duplicate review requires a surviving match. Invited/read-only events and recurring reminders remain excluded.
- Date-only reminders become overdue after their due day ends. Fresh EventKit snapshots are checked before removal.
- Scoped folder access stays alive during operations. Incomplete and cancelled scans are explicit. Duplicate removal rechecks original scan hashes and file metadata for both copies under coordinated access, including other file filters.
- Audio: preview selected range and trimmed output, show duration/size, cancel encoding, validate resulting audio track and duration before sharing.
- English/Turkish; unsigned iOS 18+ test build; prior fixes included. Build and device QA pending.

## Türkçe
- Düzenlenebilir tekrarlanan takvim etkinliklerini tek oluşum olarak inceleme ve kaldırma; gelecekteki seri korunur. Mükerrer incelemesinde bir eşleşme kalmalıdır. Davetli/salt okunur etkinlikler ve tekrarlanan hatırlatıcılar hariçtir.
- Saati olmayan görevler gün sonunda gecikmiş sayılır; silmeden önce EventKit kayıtları yeniden doğrulanır.
- İşlem boyunca klasör erişimi korunur; eksik ve iptal edilen taramalar belirtilir. Mükerrer dosyalarda iki kopyanın da tarama özeti ve bilgileri koordineli erişimle yeniden doğrulanır.
- Ses: seçili aralık ve kesilmiş çıktı önizlemesi, süre/boyut, iptal, paylaşmadan önce ses kanalı ve süre doğrulaması.
- Türkçe/İngilizce; iOS 18+ unsigned test sürümü; önceki düzeltmeler dahil. Derleme ve cihaz testi gerekli.
