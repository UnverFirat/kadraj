durum: geliştirme
özet: Kadraj — 4 panel bulgusu düzeltilip commit edildi; rakip karşılaştırması yapıldı; sırada cihaz turu (montaj çıktısı)
güncelleme: 2026-12-06
ad: Kadraj
---
## Nerede kaldık
iOS native (SwiftUI + AVFoundation) şablonlu hikâye/reel video uygulaması. 127 şablon, TR+EN. Bundle id `com.fireflysoftware.kadraj`. 6 Aralık'ta dört profilli simüle kullanıcı paneli koşuldu; ardından bulgulardan dördü düzeltildi ve iPhone 17 simulator'ında TR+EN doğrulandı, dört commit olarak `main`'e işlendi, push edilmedi. Değişen dosyalar: `EditorView.swift` (✓ tuşu satır eklemiyor, yazarken alt çubuk gizleniyor, odaklı alan görünür kalıyor, fiyat/telefon alanında sayı klavyesi, koyu ilerleme paneli + İptal), `TemplatePreview.swift` (durağan önizleme metni artık export'la aynı `TextRasterizer`'dan geçiyor), `Localizable.xcstrings` (239 → 501 anahtar), `ClipSettingsView.swift`, `TextStyleView.swift`, `PaywallView.swift`. Sahneli (montaj) 79 şablonun gerçek çıktısı simulator'da görülemiyor (`ExportFlow.swift:185`); cihaz doğrulaması hâlâ açık. Xcode 27.2 ile `swift test` derlenmiyor (`TemplateKitDemo/Demo.swift` içinde `import CoreText` eksik). Tek sayfalık eski özet `DURUM.md`.
## Sıradaki
- [ ] Cihaz doğrulaması A–F (ses başlamamalı, tek render, ses üst üste binmemeli, müzik kapatma, çıkışta çökme, ısınma)
- [ ] G: montaj export'unun metinli çıktısı — 79 şablon cihazda hiç görülmedi (en kritik)
- [ ] App Store Connect: uygulama + abonelik ürünleri, sonra `BillingBackend.resolved = .storeKit`
- [ ] GitHub Pages aç (Settings → Pages → main /docs) — gizlilik sayfası 404 = kesin ret
- [ ] CDN yükleme (`tools/publish-cdn.sh`) ve `TemplateCDNBaseURL`
- [ ] Crash reporting sağlayıcısı seç
- [ ] Panel: vitrin fotoğrafı–şablon eşleşmesi (tatlı kartında el fotoğrafı, emlak kartında kafe fotoğrafı)
- [ ] Panel: 4:5 ve 1:1 çıktısı yeniden kadraj değil, küçültme + kenar bandı; uygulama içi oynatıcı bunu göstermiyor
- [ ] Panel: arama yalnızca seçili kategoride arıyor
- [ ] Panel: Pro akışı — paywall'dan "Şimdi değil" sonuç ekranı yerine editöre düşürüyor; deneme başlayınca onay yok, kilit rozetleri kalıyor
- [ ] `TemplateKitDemo/Demo.swift`'e `import CoreText` ekle (test derlemesi kırık)
- [ ] `App/Scripts/smoke.sh` eski klip adını arıyor (`sample-03-food.mp4` → `sample-03-cafe.mp4`); montaj adımı hiç koşmuyor
- [ ] `App/StoryTemplate.storekit` ürün kimlikleri eski (`com.storytemplate.pro.*`)
- [ ] Yayın temizliği: `NSAllowsLocalNetworking`, fotoğraf izni metninin İngilizcesi, `Legal.appStoreURL`
- [ ] Önizlemede foto üstü yazının okunurluk gölgesi yok (export'ta var); `TemplateLayerBuilder.legibilityScrimTargets` ve `scrimColor(behind:)` public yapılmalı
- [ ] Sayı klavyesi yalnızca `price/fiyat/phone/telefon/tel` kimliklerinde açılıyor; `cta`, `value0` gibi alanlar kapsam dışı
- [ ] İngilizce çoğul biçimleri yok ("1 photos"); eski taslak ve Videolarım başlıkları oluşturuldukları dilde kalıyor
- [ ] Metin alanında kullanıcı yeni satır ekleyemiyor (şablonun kendi satır sonları korunuyor); istenirse ayrı bir "satır ekle" yolu gerek
## Bitenler
- [x] Karşılaştırma paneli (oturum açmadan): Canva, CapCut ve sohbet AI araçları aynı dört işe göre incelendi (6 Aralık)
- [x] Panel: İngilizce arayüzde Türkçe kalan ekranlar (klip ayarları, yazı stili, ilerleme, sonuç ekranı; en az 36 dize kataloğa girmemiş) (6 Aralık)
- [x] Panel: metin girişi — ✓ tuşu satır ekliyor, "Bitti" "Video Oluştur"un üstüne biniyor, odaklı alan kesiliyor, telefon/fiyat alanında sayı klavyesi yok (6 Aralık)
- [x] Panel: açık zeminli şablonlarda export/önizleme ilerleme yazısı okunmuyor (6 Aralık)
- [x] Panel: editördeki durağan önizleme export'la aynı değil (yazı tipi, kesilen metin); "Boyut" ayarı uzun satırda etkisiz görünüyor (6 Aralık)
- [x] Simüle kullanıcı paneli: 4 profil, ön kapı (derleme, test, duman testi) ve macOS tam export kontrolü (6 Aralık)
- [x] 16 commit pushlandı (23 Kasım)
- [x] Vitrin gerçek fotoğraflara geçti (55 CC0 foto, 254 poster)
- [x] Kullanıcı turu kusurları düzeltildi
- [x] Cihaz turu: oynatıcı sızıntısı, otomatik önizleme, çıkışta çökme
- [x] Müzik kararı: lisans alınmayacak, 21 sentez parça
## Engeller / notlar
- Karşılaştırma (6 Aralık, hesapsız web): Canva'da Türkçe fiyat listesi şablonları durağan, video şablonları tek sahne; CapCut TR web'de iş şablonu yok; ChatGPT'de video yok, Gemini'de video ₺199,99/ay. Rakip fiyatlar: Canva Pro 1.920 ₺/yıl, CapCut Pro 2.999,99 TRY/yıl. Hesaplı ve mobil uygulama denemesi yapılmadı
- Kod borcu: EditorView ~1900 satır, ExportLibrary.add ana thread'de
- Paywall fiyatları (₺399,99 / ₺79,99) koda gömülü sahte değerler; ödeme varsayılanı `local`, bu haliyle yayınlanırsa Pro ücretsiz açılır
- Simulator montaj export'unda metin, ses ve filigran yoktur, çözünürlük yarıya iner; bu bilinçli kısıt, hata değil
- Panel müziği kulakla değerlendiremedi; büyük yazı (Dynamic Type) boyutunda "Videolarım" ayrıntı düğmeleri bozuk görünüyor, varsayılan boyutta doğrulanmadı
- Ücretsiz bir çok klipli şablonda (İngilizce adı "Beat Cut") Pro parça önseçili geliyor (panel bildirdi, doğrulanmadı)
