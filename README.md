# Yazdıkça

Türkçe yazarken İngilizcesini klavyenin üstünde gösteren iPhone klavyesi (iOS 26+).
Çeviri telefonun içinde yapılır; uygulamada internete bağlanan kod yoktur.

- `Core/` mantık (testleri `Tests/main.swift`)
- `Platform/` Apple çevirisi ve ortak kayıt
- `Keyboard/` klavye
- `App/` kelimelerim, tekrar, ayarlar

Her `push` işleminde GitHub, `Yazdikca.ipa` dosyasını üretip **Releases** sayfasına koyar.

## iPhone'a kurma (Windows)

1. Apple'ın sitesindeki iTunes ve iCloud'u kur (Microsoft Store sürümü olmaz), sonra sideloadly.io'dan Sideloadly'yi kur.
2. iPhone'u kabloyla bağla, "Bu bilgisayara güven" de.
3. `Yazdikca.ipa` dosyasını Sideloadly'ye sürükle, Apple hesabını yaz, **Start**'a bas.
   Uygulama eklentilerini kaldıran bir seçenek varsa kapalı kalsın; klavye bir eklentidir.
4. iPhone: Ayarlar > Genel > VPN ve Cihaz Yönetimi > hesabın > Güven.
5. iPhone: Ayarlar > Gizlilik ve Güvenlik > Geliştirici Modu > Aç (telefon yeniden başlar).
6. Yazdıkça'yı aç, Ayarlar sekmesindeki iki adımı tamamla.

Ücretsiz Apple hesabıyla imza 7 gün sürer. Sideloadly'de otomatik yenileme açık olsun;
yenilerken hep aynı Apple hesabını kullan, yoksa kelimelerin kaybolabilir.
