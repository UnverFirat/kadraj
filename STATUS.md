durum: geliştirme
özet: Kadraj — panel 2 düzeltmeleri push edildi; sırada price-list-01 kararı, cihaz turu, GitHub Pages ve ASC
güncelleme: 2026-12-12
ad: Kadraj
---
## Nerede kaldık
iOS native (SwiftUI + AVFoundation) şablonlu hikâye/reel video uygulaması. 127 şablon, TR+EN. Bundle id `com.fireflysoftware.kadraj`. 12 Aralık'ta yayın hazırlığı turu yapıldı: 27 maddelik plan `judge` ajanından geçti, kabul edilenler kodlandı, sekiz commit hâlinde `main`'e işlenip push edildi. Yayın derlemesi artık her zaman gerçek StoreKit kullanıyor (`Store.swift`); paywall'da fiyat yüklenemedi/tekrar dene, bekleyen satın alma ve deneme uygunluğu var; sonuç ekranından açılan paywall sonuç ekranına dönüyor ve Pro alınca "Filigransız yeniden oluştur" çıkıyor; Pro şablona bağlantı ve taslak yolu kilitli (`RootView.swift`). Arama tüm kategorilerde, İngilizce çoğullar, sayı klavyesi kapsamı, ücretsiz kullanıcıya aynı ruh halinde ücretsiz parça, önizlemede okunurluk gölgesi, 17 şablonun vitrin fotoğrafı (34 poster) düzeltildi. Doğrulama: `swift test` 154/154, Debug ve Release simulator derlemesi, `App/Scripts/smoke.sh` (montaj adımı dahil) geçti. Gerçek StoreKit yolları (satın alma hatası, onay bekleme, deneme uygunluğu) yalnız derlendi; ürün olmadığı için simulator'da denenemedi. Sahneli 79 şablonun gerçek çıktısı hâlâ cihazda görülmedi (`ExportFlow.swift:185`); macOS'ta uçtan uca montaj testi eklendi (`MontageExportTests`). Aynı gün `924224d` ile simüle kullanıcı panelinin 2. turu koşuldu (4 profil, sessiz): dördü de eskisinden iyi buldu; kafe sahibi "kullanırım" dedi, kuaför ve emlakçı istedikleri şablon Pro olduğu için "kısmen", İngilizce içerik üreticisi "kısmen". Simulator'daki kesik metin ve düz stiller yalnız simulator katmanından (`MontagePreviewOverlay`); macOS render'ında metin tam. Bulgu listesi `judge`'dan geçti; seçilen beş küçük düzeltme (9, 12, 10, 3, 4) yapıldı: `swift test` 166/166, Debug ve Release derlemesi, duman testi geçti.
## Sıradaki
- [ ] Cihaz doğrulaması A–F (ses başlamamalı, tek render, ses üst üste binmemeli, müzik kapatma, çıkışta çökme, ısınma)
- [ ] G: montaj export'unun metinli çıktısı — 79 şablon cihazda hiç görülmedi (en kritik)
- [ ] App Store Connect: uygulama + abonelik ürünleri, sonra `BillingBackend.resolved = .storeKit`
- [ ] GitHub Pages aç (Settings → Pages → main /docs) — gizlilik sayfası 404 = kesin ret
- [ ] CDN yükleme (`tools/publish-cdn.sh`) ve `TemplateCDNBaseURL`
- [ ] İlk CDN yayınından önce `hideWhenEmpty` eklenen 31 şablonun manifest `version`'ını artır ve `make-manifest.py` çalıştır
- [ ] Crash reporting sağlayıcısı seç
- [ ] Panel: 4:5 ve 1:1 çıktısı yeniden kadraj değil, küçültme + kenar bandı; uygulama içi oynatıcı bunu göstermiyor (12 Aralık düzeltme: oynatıcı seçili oranı gösteriyor, `ExportResultView.swift:90`; kalan iş yalnız gerçek yeniden yerleşim)
- [ ] Metin alanında kullanıcı yeni satır ekleyemiyor (şablonun kendi satır sonları korunuyor); istenirse ayrı bir "satır ekle" yolu gerek
- [ ] Karar: `price-list-01` (Hizmet Fiyatları) ücretsiz olsun mu — kuaförün ücretsiz fiyat listesi yok; fiyatlandırma kararı
- [ ] Karar: aylık planda deneme var mı (`MAGAZA.md:142` "3 gün" diyor, `.storekit` aylıkta deneme tanımlamıyor); ürün kimlikleri `MAGAZA.md:228-229`'da hâlâ açık
- [ ] İngilizce fotoğraf izni cümlesini onayla: "Kadraj saves the videos you create to your Photos library." (`InfoPlist.xcstrings`)
- [ ] ASC ürünleri gelince Xcode StoreKit testinde dene: satın alma hatası, onay bekleyen satın alma, denemesini kullanmış kullanıcı, yenileme sonrası ilk açılış
- [ ] `Legal.appStoreURL` hâlâ yer tutucu; App Store kimliği gelince tek satır
- [ ] Vitrin: saç, tırnak, et yemeği ve iç mekân fotoğrafı yok (saç/tırnak kartları makyaj, "Fırın Kuzu Tandır" başka yemek, oda turu dış cephe ile çıkıyor)
- [ ] Çökme tanılama (MetricKit) ertelendi: simulator'da doğrulanamıyor, sağlayıcı kararı açık
- [ ] Cihaz turuna ekle: klavye açıkken alttaki alana ilk dokunuş kayboluyor mu; video eklenince müzik listesinde "orijinal ses" satırı çıkıyor mu
- [ ] Gönderim sonrası (panel 2): Pro şablonu görmeden paywall (önizleme izni), metin alanında temizle düğmesi, paylaşımda okunur dosya adı, yemek kartlarına uygun fotoğraf
## Bitenler
- [x] Panel 2 düzeltmeleri: "m²" büyük harfte küçük kalıyor, boş rozet metninde hap çizilmiyor (`hideWhenEmpty`, 31 şablon), arama kelime kelime, devam şeridi yazarken gizli, paywall/klip sırası/karşılama metinleri (12 Aralık)
- [x] Simüle kullanıcı paneli 2. tur (12 Aralık)
- [x] Yayın hazırlığı turunu commit et ve push et (sekiz commit, 12 Aralık)
- [x] Yayın hazırlığı turu: ödeme varsayılanı, paywall hata durumları, Pro kilidi, deneme uygunluğu, montaj uçtan uca testi (12 Aralık)
- [x] Panel: vitrin fotoğrafı–şablon eşleşmesi (tatlı kartında el fotoğrafı, emlak kartında kafe fotoğrafı) (12 Aralık)
- [x] Panel: arama yalnızca seçili kategoride arıyor (12 Aralık)
- [x] Panel: Pro akışı — paywall'dan "Şimdi değil" sonuç ekranı yerine editöre düşürüyor; deneme başlayınca onay yok, kilit rozetleri kalıyor (12 Aralık)
- [x] `TemplateKitDemo/Demo.swift`'e `import CoreText` ekle (test derlemesi kırık) (12 Aralık)
- [x] `App/Scripts/smoke.sh` eski klip adını arıyor (`sample-03-food.mp4` → `sample-03-cafe.mp4`); montaj adımı hiç koşmuyor (12 Aralık)
- [x] `App/StoryTemplate.storekit` ürün kimlikleri eski (`com.storytemplate.pro.*`) (12 Aralık)
- [x] Yayın temizliği: `NSAllowsLocalNetworking`, fotoğraf izni metninin İngilizcesi, `Legal.appStoreURL` (12 Aralık)
- [x] Önizlemede foto üstü yazının okunurluk gölgesi yok (export'ta var); `TemplateLayerBuilder.legibilityScrimTargets` ve `scrimColor(behind:)` public yapılmalı (12 Aralık)
- [x] Sayı klavyesi yalnızca `price/fiyat/phone/telefon/tel` kimliklerinde açılıyor; `cta`, `value0` gibi alanlar kapsam dışı (12 Aralık)
- [x] İngilizce çoğul biçimleri yok ("1 photos"); eski taslak ve Videolarım başlıkları oluşturuldukları dilde kalıyor (12 Aralık)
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
- 12 Aralık: yayın derlemesi her zaman StoreKit kullanır; ASC ürünleri tanımlanana kadar yayın derlemesinde Pro açılamaz. Aşağıdaki "ödeme varsayılanı `local`" notu yalnız Debug için geçerli
- `judge` kararıyla yapılmayanlar: başlıkların dile göre türetilmesi (RET), Videolarım'da gerçek oran (RET), kullanıcının satır eklemesi (ERTELE)
- Karşılaştırma (6 Aralık, hesapsız web): Canva'da Türkçe fiyat listesi şablonları durağan, video şablonları tek sahne; CapCut TR web'de iş şablonu yok; ChatGPT'de video yok, Gemini'de video ₺199,99/ay. Rakip fiyatlar: Canva Pro 1.920 ₺/yıl, CapCut Pro 2.999,99 TRY/yıl. Hesaplı ve mobil uygulama denemesi yapılmadı
- Kod borcu: EditorView ~1900 satır, ExportLibrary.add ana thread'de
- Paywall fiyatları (₺399,99 / ₺79,99) koda gömülü sahte değerler; ödeme varsayılanı `local`, bu haliyle yayınlanırsa Pro ücretsiz açılır
- Simulator montaj export'unda metin, ses ve filigran yoktur, çözünürlük yarıya iner; bu bilinçli kısıt, hata değil
- Panel müziği kulakla değerlendiremedi; büyük yazı (Dynamic Type) boyutunda "Videolarım" ayrıntı düğmeleri bozuk görünüyor, varsayılan boyutta doğrulanmadı
- Ücretsiz bir çok klipli şablonda (İngilizce adı "Beat Cut") Pro parça önseçili geliyor (panel bildirdi, doğrulanmadı)
