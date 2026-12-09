<div align="center">

# SwipeClean

**Galerini her kaydırmada biraz daha temizle.**

SwiftUI ve PhotoKit ile geliştirilen native iOS fotoğraf ve video temizleme uygulaması.

[![iOS](https://img.shields.io/badge/iOS-17%2B-000000?logo=apple&logoColor=white)](https://www.apple.com/ios/)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-Native-F05138?logo=swift&logoColor=white)](https://developer.apple.com/swiftui/)
[![Sürüm](https://img.shields.io/badge/sürüm-0.2.0-00BFA6)](https://github.com/2xytalha/SwipeClean/releases)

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
- Türkçe ve İngilizce dil desteği.
- Titreşim geri bildirimi ve silme öncesi inceleme.

## İndirme ve kurulum

**Gereksinimler:** iOS 17 veya üzeri iPhone, uyumlu sertifika ve provisioning profili.

IPA dosyaları imzasızdır; App Store üzerinden dağıtılmaz.

1. [Releases](https://github.com/2xytalha/SwipeClean/releases) sayfasından istediğin IPA'yı indir. Alternatif olarak [v0.2.0 başarılı derlemesinin](https://github.com/2xytalha/SwipeClean/actions/runs/48416541595) Artifacts bölümünü kullan (giriş gerekebilir ve dosyaların süresi dolabilir).
2. ZIP olarak indirdiysen Dosyalar uygulamasında çıkart.
3. IPA'yı ESign veya KawaSigner gibi uyumlu bir imzalama aracına aktar.
4. Kendi geçerli sertifikan ve profilinle imzala ve kur.
5. Fotoğraflar erişimine izin ver. Tüm galeriyi incelemek için tam erişim gerekir.

Güncelleme sırasında mümkünse aynı Bundle ID ve uyumlu imzalama bilgilerini kullan. İlk silme testini önemsiz fotoğraflarla yap.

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
