<div align="center">

# SwipeClean

**Galerini her kaydırmada biraz daha temizle.**

SwiftUI ve PhotoKit ile geliştirilen native iOS fotoğraf ve video temizleme uygulaması.

[![iOS](https://img.shields.io/badge/iOS-17%2B-000000?logo=apple&logoColor=white)](https://www.apple.com/ios/)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-Native-F05138?logo=swift&logoColor=white)](https://developer.apple.com/swiftui/)
[![Sürüm](https://img.shields.io/badge/sürüm-0.4.1-00BFA6)](https://github.com/2xytalha/SwipeClean/releases)

[İndir](https://github.com/2xytalha/SwipeClean/releases) · [Sürüm notları](CHANGELOG.md) · [English](README.md)

</div>

## SwipeClean nedir?

iPhone galerindeki fotoğrafları ve videoları tek tek seçmek yerine sağa ve sola kaydırarak incele. Saklamak istediğin anıları koru, gereksiz öğeleri işaretle ve son olarak topluca sil.

Üyelik, abonelik, reklam veya analiz sistemi yoktur.

## Nasıl kullanılır?

| Hareket | İşlem |
| :--- | :--- |
| ← Sola kaydır | Silinmek üzere işaretle |
| Sağa kaydır → | Sakla |
| ↑ Yukarı kaydır | Favorilere ekle |
| ↓ Aşağı kaydır | Favorilerden çıkar |
| Çift dokun | Tam ekran ön izleme |
| Tam ekranda aşağı kaydır | Normal yakınlaştırmada kapat |
| ↶ Geri al | Son kararı geri al |
| İncele | Silinecek öğeleri kontrol et veya geri al |
| Sil | iOS sistem onayından sonra seçilenleri sil |

Kaydırırken hiçbir öğe doğrudan silinmez. Silinen öğeler Fotoğraflar uygulamasındaki **Son Silinenler** albümüne taşınır. Depolama alanını hemen geri kazanmak için bu albümden kalıcı olarak silmen gerekir.

## Özellikler

- Native SwiftUI arayüzü, iOS 26 ve üzerinde Liquid Glass kontrolleri.
- Fotoğraf ve video ön izlemesi, video oynatma.
- Fotoğraf, video, ekran görüntüsü ve ay filtreleri.
- En yeni, en eski ve rastgele sıralama.
- Temizleme ilerlemesini kaydetme ve kaldığın yerden devam etme.
- Galeri istatistikleri ve ilerleme takibi.
- Varsayılan olarak etkin favori koruması.
- Büyük galeriler için görüntü önbelleği ve ön yükleme.
- Açık, koyu ve sistem temaları.
- Uygulama içinden seçilebilen 12 dil ve Arapça sağdan sola arayüz.
- Akıllı temizlik: benzer fotoğraflar, olası kopyalar, bulanık fotoğraflar, büyük dosyalar, ekran görüntüleri ve ekran kayıtları.
- Albüm ve ay bazında inceleme, temizlik geçmişi ve toplam tahmini silinen dosya boyutu.
- Büyük dosyalarda kalite seçenekli sıkıştırma ve ayrı kopya kaydetme; orijinali silmek isteğe bağlıdır ve onay gerektirir.
- Dört sütunlu seçim ekranında sekiz uyumlu ikon ve renk teması: İnci, Okyanus, Lavanta, Grafit, Kehribar, Gül, Zümrüt ve Yakut.
- Dil ve tema değişiminde uygulama kapatılmadan arayüz yenilenir.
- Baştan tekrar oynatılabilen kullanım rehberi.
- Titreşim geri bildirimi ve silme öncesi inceleme.

## Desteklenen diller

Türkçe, İngilizce, Basitleştirilmiş Çince, Japonca, Arapça, Almanca, İspanyolca, Brezilya Portekizcesi, Fransızca, Hintçe, Endonezce ve Rusça.

Akıllı tarama sonuçları ve alan kazancı tahminidir; kesin kopya tespiti veya ölçülmüş boş disk alanı değildir. Yalnızca bulutta bulunan öğeler atlanabilir. Sıkıştırmada bazı üst veriler korunmayabilir. Alternatif ikon desteği imzalama yöntemine bağlı olabilir.

## Sideloading (Kurulum)

SwipeClean, iOS 17 ve üzeri iPhone'larda [AltStore Classic](https://altstore.io/) veya [SideStore](https://sidestore.io/) ile kurulabilir.

### Kaynağı ekle (önerilen)

Uygulamayı görüntülemek ve yeni sürümler kaynağa eklendiğinde güncellemeleri almak için aşağıdaki adresi AltStore Classic veya SideStore'a kaynak olarak ekle:

```text
https://raw.githubusercontent.com/2xytalha/SwipeClean/main/sideload/source.json
```

### IPA dosyasını manuel kur

1. iPhone'unda [Releases](https://github.com/2xytalha/SwipeClean/releases) sayfasından `SwipeClean-v<sürüm>-unsigned.ipa` dosyasını indir.
2. AltStore Classic veya SideStore'u aç, **My Apps** bölümünde **+** simgesine dokun ve IPA dosyasını seç.
3. Geçerli bir imzalama sertifikan ve uyumlu provisioning profilin varsa IPA'yı kendin imzalayıp kurabilirsin.

IPA imzasızdır ve kurulmadan önce imzalanmalıdır. SwipeClean'i açınca Fotoğraflar erişimine izin ver. Tüm galeriyi incelemek için tam erişim gerekir.

Güncellerken ilerlemenin korunması için aynı Bundle ID ve uyumlu imzalama bilgilerini kullan. İlk silme testini önemsiz öğelerle yap.

## Kaynak koddan derleme

Xcode 26 kurulu bir macOS ortamında:

```bash
git clone https://github.com/2xytalha/SwipeClean.git
cd SwipeClean
brew install xcodegen
swift scripts/generate-icon.swift
xcodegen generate
open SwipeClean.xcodeproj
```

Gerçek cihazda çalıştırmak için Xcode'da imzalama takımını seç. [GitHub Actions](.github/workflows/build-ipa.yml) ile imzasız IPA otomatik oluşturulur. Ayrıntılar için [BUILD.md](BUILD.md) dosyasına bak.

## Gizlilik

Galeri işlemleri cihazda yapılır ve inceleme kararları yerel olarak saklanır. SwipeClean bir sunucuya fotoğraf yüklemez. iCloud'da bulunan medya ön izlemeleri Apple'ın Fotoğraflar altyapısı üzerinden indirilebilir.

## Geri bildirim

Hataları ve önerileri [GitHub Issues](https://github.com/2xytalha/SwipeClean/issues) üzerinden paylaşabilirsin. iOS ve uygulama sürümünü belirt; özel fotoğraflarını veya sertifika bilgilerini paylaşma.

## Geliştirici

**Talha Ateş**

[GitHub](https://github.com/2xytalha) · [Web sitesi](https://talhaates.qd.je)
