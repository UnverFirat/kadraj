import Foundation
import SwiftUI
import TemplateKit

/// Abonelik durumunun UI tarafındaki sahibi. Mağaza işini `EntitlementProvider`
/// yapar; bu sınıf yalnız durumu yayınlar ve kilit kurallarını (`Entitlements`)
/// sunar. Hangi sağlayıcının takılı olduğunu UI hiç bilmez.
///
/// Sağlayıcı seçimi (bkz. `BillingBackend`): yayın derlemesinde HER ZAMAN
/// `storekit` (gerçek App Store). Yalnız debug derlemede `--billing` bayrağı
/// okunur ve varsayılan `local`dir (mağazasız demo).
///
/// Screenshot otomasyonu: `--pro` Pro başlatır, `--free` aboneliği sıfırlar
/// (yalnız yerel sağlayıcıda geçerli — gerçek mağazada hak uydurulmaz).
@MainActor
final class Store: ObservableObject {
    @Published private(set) var status: EntitlementStatus = .free
    @Published var isPurchasing = false
    /// Paywall'ı tetikleyen bağlam (başlıkta gösterilir).
    @Published var paywallReason: String?
    /// Mağazadan gelen ürünler. Gerçek mağazada ilk anda BOŞ olabilir —
    /// paywall bu durumda fiyat yerine yükleniyor gösterir.
    @Published private(set) var products: [SubscriptionProduct] = []
    /// Ürün listesinin durumu. Paywall üçünü ayrı gösterir: yükleniyor,
    /// fiyatlar, "yüklenemedi + Tekrar dene".
    @Published private(set) var productLoadState: ProductLoadState = .loading
    /// Bir kerelik "ilk videon bizden" hakkı harcandı mı (diskten okunur).
    @Published private(set) var didUseFirstFreeExport = false
    /// `status` GÜVENİLİR mi: haklar en az bir kez okundu mu.
    ///
    /// Gerçek mağazada ilk okuma eşzamansız; önbellek boşken (yeni kurulum) ya
    /// da süresi geçmişken (her yenilemeden sonraki ilk açılış) Pro kullanıcı
    /// o ana kadar `free` görünür. Kalıcı karar veren yerler (editör kapısının
    /// paywall'ı, editörün müzik koruması) bu bayrağı bekler. Yerel
    /// sağlayıcıda ve önbellek zaten Pro diyorsa baştan `true`; aksi halde ilk
    /// okuma bitince (başarısız olsa ya da zaman aşımına uğrasa da) `true`
    /// olur — sonsuza kadar `false` kalmaz.
    @Published private(set) var entitlementsLoaded = false

    enum ProductLoadState { case loading, loaded, failed }

    /// Satın alma denemesinin sonucu — paywall hangi satırı göstereceğine
    /// buna göre karar verir. `cancelled` bir hata DEĞİL: kullanıcı kendi
    /// vazgeçti, ekranda hiçbir şey yazmaz.
    enum PurchaseOutcome { case purchased, cancelled, pending, failed }

    let backend: BillingBackend
    private let provider: EntitlementProvider
    /// Yerel sağlayıcı takılıysa demo bayraklarını (`--pro`) uygulayabilmek için.
    private let local: LocalEntitlementProvider?
    /// İlk ücretsiz export hakkının kalıcı defteri (abonelikten bağımsız).
    private let firstFreeExport: FirstFreeExportLedger
    /// Kaçıncı ürün yüklemesi sürüyor: geç dönen ESKİ bir deneme (ya da onun
    /// zaman aşımı) yenisinin durumunu ezmesin.
    private var productLoadAttempt = 0
    /// Ürünler bu kadar sürede gelmezse paywall "yüklenemedi"ye geçer.
    private static let productLoadTimeout: UInt64 = 8_000_000_000
    /// İlk hak okuması bu kadar sürede dönmezse beklemekten vazgeçilir
    /// (okuma yerel ve normalde anlık; takılırsa editör kapısı kilitlenmesin).
    private static let entitlementLoadTimeout: UInt64 = 3_000_000_000
    /// `start()` içinde ilk hak okumasını (ya da zaman aşımını) bekleyen yer.
    private var entitlementWaiter: CheckedContinuation<Void, Never>?

    init(backend requested: BillingBackend = .resolved) {
        #if DEBUG
        let backend = requested
        #else
        // Yayın derlemesinde yerel sağlayıcı HİÇ kurulmaz: o sağlayıcı ücret
        // kesmeden Pro veriyor. Çağıran ne isterse istesin gerçek mağaza.
        let backend = BillingBackend.storeKit
        #endif
        self.backend = backend
        let arguments = ProcessInfo.processInfo.arguments
        // Defter YEREL bir değişken üzerinden kullanılır: aşağıdaki demo
        // bayrakları `provider`/`local` atanmadan önce çalışıyor, o noktada
        // `self`'e dokunmak henüz serbest değil.
        let ledger = FirstFreeExportLedger()
        firstFreeExport = ledger
        switch backend {
        case .storeKit:
            local = nil
            provider = StoreKitEntitlementProvider()
        case .local:
            let localProvider = LocalEntitlementProvider()
            #if DEBUG
            // Demo/screenshot bayrakları YALNIZ debug derlemede: yayınlanan
            // uygulamada bir başlatma argümanı Pro açamamalı.
            if arguments.contains("--free") { localProvider.reset() }
            // "--free" temiz bir kurulum taklidi olmalı: ilk ücretsiz hak da
            // geri gelsin. Bandı ve filigranı görmek isteyen ekran görüntüsü
            // akışı için ayrıca "--used-free-export" var.
            if arguments.contains("--free") { ledger.reset() }
            if arguments.contains("--used-free-export") { ledger.markUsed() }
            if arguments.contains("--pro") {
                // Mağazadan geçmeden Pro başlat. Senkron — hemen başlayan
                // otomatik export doğru durumu görsün.
                localProvider.grant(localProvider.products[1])
            }
            #endif
            local = localProvider
            provider = localProvider
        }
        status = provider.status
        // Yerel sağlayıcı senkron ve kesin; önbellek Pro diyorsa da beklemeye
        // gerek yok (dönen Pro kullanıcı açılışta hiç yükleniyor görmesin).
        entitlementsLoaded = local != nil || status.isPro
        products = provider.products
        productLoadState = products.isEmpty ? .loading : .loaded
        didUseFirstFreeExport = ledger.isUsed
    }

    /// Gerçek mağazada ürünleri ve hakları çeker (yerel sağlayıcıda anında
    /// döner). Açılışta bir kez çağrılır.
    func start() async {
        guard let storeKit = provider as? StoreKitEntitlementProvider else { return }
        // HAKLAR ÖNCE: okuma yerel, ürünler ağ çağrısı. Eskiden haklar ürün
        // isteğinin ARDINDAN okunuyordu ve Pro kullanıcı o süre boyunca
        // ücretsiz sayılıyordu (kilit rozetleri, editör kapısında paywall).
        await loadEntitlements(from: storeKit)
        await loadProducts(from: storeKit) {
            let fresh = await storeKit.start()
            if fresh != self.status { self.status = fresh }
        }
    }

    /// İlk hak okuması: sonucu yayınlar ve `entitlementsLoaded`'ı açar.
    ///
    /// En fazla `entitlementLoadTimeout` bekler. Okuma daha geç dönerse sonucu
    /// yine yazılır (mağazanın cevabı her zaman kazanır), ama açılış onu
    /// beklemez.
    private func loadEntitlements(from storeKit: StoreKitEntitlementProvider) async {
        await withCheckedContinuation { (waiter: CheckedContinuation<Void, Never>) in
            entitlementWaiter = waiter
            Task { @MainActor in
                let fresh = await storeKit.refreshEntitlements()
                if !self.isPurchasing, fresh != self.status { self.status = fresh }
                self.finishEntitlementLoad()
            }
            Task { @MainActor in
                try? await Task.sleep(nanoseconds: Self.entitlementLoadTimeout)
                self.finishEntitlementLoad()
            }
        }
    }

    /// İlk okuma da zaman aşımı da buraya düşer; bekleyen yalnız BİR kez uyanır.
    private func finishEntitlementLoad() {
        if !entitlementsLoaded { entitlementsLoaded = true }
        entitlementWaiter?.resume()
        entitlementWaiter = nil
    }

    /// Ürünleri mağazadan YENİDEN ister. Açılışta internet yoksa ya da mağaza
    /// cevap vermediyse paywall'daki "Tekrar dene" bunu çağırır.
    func reloadProducts() async {
        guard let storeKit = provider as? StoreKitEntitlementProvider else { return }
        await loadProducts(from: storeKit) { await storeKit.loadProducts() }
    }

    /// Ürün yüklemesinin ortak iskeleti: durumu "yükleniyor"a çeker, işi
    /// yapar, sonucu yazar. Mağaza `productLoadTimeout` içinde dönmezse durum
    /// beklemeden "yüklenemedi" olur — paywall sonsuza kadar dönen bir
    /// göstergeyle kalmasın. Geç de olsa ürün gelirse durum düzelir.
    private func loadProducts(from storeKit: StoreKitEntitlementProvider,
                              _ work: () async -> Void) async {
        productLoadAttempt += 1
        let attempt = productLoadAttempt
        if products.isEmpty { productLoadState = .loading }
        let timeout = Task { [weak self] in
            try? await Task.sleep(nanoseconds: Self.productLoadTimeout)
            guard !Task.isCancelled, let self,
                  attempt == self.productLoadAttempt, self.products.isEmpty else { return }
            self.productLoadState = .failed
        }
        await work()
        timeout.cancel()
        products = storeKit.products
        guard attempt == productLoadAttempt else { return }
        productLoadState = products.isEmpty ? .failed : .loaded
    }

    /// Hakları sağlayıcıdan yeniden okur (uygulama öne geldiğinde çağrılır):
    /// yenileme, süre bitimi, iade ve onay bekleyen satın almanın sonucu
    /// uygulama yeniden başlatılmadan arayüze ulaşsın.
    ///
    /// UCUZ ve SESSİZ: ağ çağrısı yok (StoreKit cihazdaki işlem kayıtlarını
    /// okur), durum değişmediyse hiçbir şey yayınlanmaz — ekran kıpırdamaz.
    func refresh() async {
        // Süren bir satın almanın sonucunu `purchase` yazar; araya girip eski
        // durumu geri yazmayalım (ödeme sayfası kapanınca da öne geliyoruz).
        guard !isPurchasing else { return }
        let fresh: EntitlementStatus
        if let storeKit = provider as? StoreKitEntitlementProvider {
            fresh = await storeKit.refreshEntitlements()
        } else {
            fresh = provider.status
        }
        guard !isPurchasing, fresh != status else { return }
        status = fresh
    }

    var entitlements: Entitlements {
        Entitlements(status: status, didUseFirstFreeExport: didUseFirstFreeExport)
    }

    /// Kullanıcı en az bir videoyu BİTİRDİ mi.
    ///
    /// Pro davetlerinin (galeri üst bandı) sırası buna bağlı: değer görülmeden
    /// yapılan teklif dönüşmüyor. İlk ücretsiz hak tam da ilk başarılı
    /// export'ta tükendiği için tek bayrak iki soruya birden cevap veriyor.
    var hasFinishedAVideo: Bool { didUseFirstFreeExport }

    /// Bir kerelik ücretsiz hakkı tüketir.
    ///
    /// Yalnız export BAŞARIYLA bittiğinde çağrılır — başlarken değil: render
    /// yarıda patlarsa ya da kullanıcı iptal ederse hediyesini kaybetmemeli.
    /// Pro'da hiç devreye girmez (bkz. `Entitlements.hasFirstFreeExport`).
    func markFirstFreeExportUsed() {
        guard !status.isPro, !didUseFirstFreeExport else { return }
        firstFreeExport.markUsed()
        didUseFirstFreeExport = true
    }

    func showPaywall(reason: String) {
        paywallReason = reason
        Analytics.shared.log(.paywallShown(reason: reason))
    }

    @discardableResult
    func purchase(_ product: SubscriptionProduct) async -> PurchaseOutcome {
        isPurchasing = true
        defer { isPurchasing = false }
        if local != nil {
            // Gerçek mağaza akışının gecikmesini taklit et (buton durumları görünsün).
            Analytics.shared.log(.purchaseStarted(productID: product.id))
            try? await Task.sleep(nanoseconds: 400_000_000)
        }
        do {
            status = try await provider.purchase(product)
            if local != nil {
                Analytics.shared.log(.purchaseCompleted(productID: product.id,
                                                        plan: product.plan.rawValue,
                                                        trial: status.inTrial))
            }
            paywallReason = nil
            refreshTrialEligibility()
            return .purchased
        } catch {
            // Gerçek sağlayıcı olayı kendi kaydeder (iptal/doğrulanamadı ayrımı
            // orada bilinir); burada yalnız UI durumu geri alınır.
            if local != nil {
                Analytics.shared.log(.purchaseFailed(productID: product.id, reason: "local"))
            }
            // Sonuç paywall'a döner: iptal sessiz geçer, onay bekleyen işlem
            // hata gibi gösterilmez, gerisi kısa bir hata satırı olur.
            switch error as? EntitlementError {
            case .cancelled: return .cancelled
            case .pending: return .pending
            default: return .failed
            }
        }
    }

    func restore() async -> Bool {
        guard let restored = try? await provider.restore() else {
            if local != nil { Analytics.shared.log(.restoreCompleted(success: false)) }
            return false
        }
        status = restored
        paywallReason = nil
        if local != nil { Analytics.shared.log(.restoreCompleted(success: true)) }
        refreshTrialEligibility()
        return true
    }

    /// Satın alma / geri yüklemeden sonra ürünleri yeniden ister: deneme hakkı
    /// artık kullanıldı, paywall "ücretsiz deneme" sözünü vermeye devam etmesin.
    ///
    /// BEKLENMEZ: ağ çağrısı. `purchase` içinde beklenseydi `isPurchasing` o
    /// süre boyunca `true` kalırdı (düğmeler kilitli, `refresh` devre dışı).
    private func refreshTrialEligibility() {
        Task { await reloadProducts() }
    }
}

/// Hangi ödeme arka ucunun kullanılacağı.
///
/// YAYIN derlemesi her zaman `storeKit` kullanır: `local` ücret kesmeden Pro
/// verdiği için mağazaya çıkan bir derlemede seçilebilir olmamalı. Debug
/// derlemede varsayılan `local` kalır: App Store Connect'te ürünler
/// tanımlanana kadar gerçek satın alma denemesi hata verir, demo ve
/// screenshot akışı da kırılır.
///
/// RevenueCat: `RevenueCatEntitlementProvider` TemplateKit'te hazır ve testli,
/// yalnız `PurchasesBridge`'i uygulayan SDK adaptörü eksik (SDK bağımlılığı
/// bilinçli olarak henüz eklenmedi). Bridge yazıldığında buraya üçüncü bir
/// seçenek olarak girer.
enum BillingBackend: String {
    case local
    case storeKit = "storekit"

    /// Debug: `--billing storekit` / `--billing local`; verilmezse `local`.
    /// Yayın: bayrak okunmaz, her zaman `storeKit`.
    static var resolved: BillingBackend {
        #if DEBUG
        let arguments = ProcessInfo.processInfo.arguments
        if let index = arguments.firstIndex(of: "--billing"), index + 1 < arguments.count,
           let backend = BillingBackend(rawValue: arguments[index + 1].lowercased()) {
            return backend
        }
        return .local
        #else
        return .storeKit
        #endif
    }
}
