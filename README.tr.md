<div align="center">

<img src="docs/assets/banner-tr.svg" alt="SwipeClean" width="100%">

**Galerini her kaydırmada biraz daha temizle.**

SwiftUI ve PhotoKit ile geliştirilen native iOS fotoğraf ve video temizleme uygulaması.

[![iOS](https://img.shields.io/badge/iOS-17%2B-000000?logo=apple&logoColor=white)](https://www.apple.com/ios/)
[![SwiftUI](https://img.shields.io/badge/SwiftUI-Native-F05138?logo=swift&logoColor=white)](https://developer.apple.com/swiftui/)
[![Sürüm](https://img.shields.io/github/v/release/2xytalha/SwipeClean?color=008f7a&label=release)](https://github.com/2xytalha/SwipeClean/releases)

[**IPA İndir**](https://github.com/2xytalha/SwipeClean/releases/latest) · [Sürüm notları](CHANGELOG.md) · [English](README.md)

</div>

## SwipeClean nedir?

iPhone galerindeki fotoğrafları ve videoları tek tek seçmek yerine sağa ve sola kaydırarak incele. Saklamak istediğin anıları koru, gereksiz öğeleri işaretle ve son olarak topluca sil.

**Ücretsiz. Üyelik, abonelik, reklam veya analiz sistemi yok.**

| 4 kaydırma yönü | 8 ikon teması | 12 dil |
| :---: | :---: | :---: |
| Sakla, sil ve favorileri yönet | İkon ve vurgu rengi uyumu | Uygulama içinden değiştir |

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

| | |
| :--- | :--- |
| **Kaydır ve incele** <br> Dört yönlü kaydırma, geri alma, fotoğraf/video ön izlemesi, tam ekran, titreşim ve silme öncesi inceleme. | **Akıllı temizlik** <br> Benzer, olası kopya, bulanık fotoğraflar, büyük dosyalar, ekran görüntüleri ve kayıtları. |
| **Galerini düzenle** <br> Albüm, ay ve medya filtreleri, en yeni/en eski/rastgele sıralama, kayıtlı inceleme ilerlemesi. | **Depolama bilgileri** <br> Temizlik geçmişi, galeri istatistikleri, toplam tahmini silinen boyut ve büyük dosya sıkıştırma. |
| **iPhone için geliştirildi** <br> Native SwiftUI, iOS 26+ Liquid Glass, ön yükleme, sistem/açık/koyu görünüm. | **Kişiselleştir** <br> Sekiz uyumlu ikon ve renk teması, 12 dil, Arapça RTL ve tekrar oynatılabilen kullanım rehberi. |

Favori koruması varsayılan olarak açıktır. Sıkıştırma ayrı bir kopya kaydeder; orijinal onaysız silinmez.

### Sekiz renk teması

`İnci` · `Okyanus` · `Lavanta` · `Grafit` · `Kehribar` · `Gül` · `Zümrüt` · `Yakut`

Dil ve tema değişimlerinde uygulama kapatılmadan arayüz yenilenir.

## Desteklenen diller

| | | |
| :--- | :--- | :--- |
| 🇹🇷 Türkçe | 🇬🇧 English | 🇨🇳 简体中文 |
| 🇯🇵 日本語 | 🇸🇦 العربية | 🇩🇪 Deutsch |
| 🇪🇸 Español | 🇧🇷 Português (Brasil) | 🇫🇷 Français |
| 🇮🇳 हिन्दी | 🇮🇩 Bahasa Indonesia | 🇷🇺 Русский |

Akıllı tarama sonuçları ve alan kazancı tahminidir; kesin kopya tespiti veya ölçülmüş boş disk alanı değildir. Yalnızca bulutta bulunan öğeler atlanabilir. Sıkıştırmada bazı üst veriler korunmayabilir. Alternatif ikon desteği imzalama yöntemine bağlı olabilir.

## Sideloading (Kurulum)

SwipeClean, iOS 17 ve üzeri iPhone'larda [AltStore Classic](https://altstore.io/) veya [SideStore](https://sidestore.io/) ile kurulabilir.

### Kaynağı ekle (önerilen)

AltStore Classic veya SideStore içinde **Sources / Kaynaklar → +** bölümüne aşağıdaki ortak **2xytalha** kaynak adresini ekle. SwipeClean, Nurturia ve ileride kataloğa eklenecek uygulamalar tek yerde görünür; yayınlanan yeni IPA sürümleri katalogda otomatik güncellenir.

```text
https://raw.githubusercontent.com/2xytalha/my-webpage/main/sideload/source.json
```

[Ortak kaynak dosyası](https://raw.githubusercontent.com/2xytalha/my-webpage/main/sideload/source.json) · [Katalog bilgileri](https://github.com/2xytalha/my-webpage/tree/main/sideload)

Daha önce yalnızca SwipeClean kaynağını eklediysen, yeni ortak kaynağa geçerken eski kaynağı kaldırabilirsin; uygulamayı silmen gerekmez. Bu kaynak AltStore PAL için değildir.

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
