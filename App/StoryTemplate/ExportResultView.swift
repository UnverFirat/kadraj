import SwiftUI
import AVFoundation
import TemplateKit

/// "Videon hazır" ekranı — uygulamanın ÖDÜL anı.
///
/// Neden ayrı bir tam ekran: eskiden export bitince editörün küçük 9:16 sahnesi
/// sessizce oynayan videoya dönüşüyor, altındaki düğmeler "Kaydet / Paylaş"
/// oluyordu. Kullanıcının emek verdiği iş bittiğinde ekranda hiçbir şey
/// "oldu!" demiyordu; üstelik video, düzenleme alanlarıyla aynı ekranı
/// paylaştığı için küçücük kalıyordu. Burada video tüm ekranı alır, tek bir
/// onay cümlesi ve iki net eylem vardır.
///
/// Ekran KAPANDIĞINDA editör `.idle`'a döner (bkz. `EditorView.dismissResult`) —
/// böylece kullanıcı metnini değiştirip videoyu yeniden oluşturabilir. Eski
/// akışta export'tan sonra "Video Oluştur" düğmesi kaybolduğu için düzenlemeye
/// devam eden kullanıcı kilitleniyordu.
struct ExportResultView<Overlay: View>: View {
    let url: URL
    let templateID: String
    /// Şablonun kullanıcıya görünen adı — farklı oran çıktıları "Videolarım"da
    /// hangi işten geldiği belli olsun diye bu adla kaydediliyor.
    let templateName: String
    let duration: Double
    let accentHex: String
    /// Ücretsiz kullanıcıya filigranı kaldırma yolu burada da açık dursun.
    let showsProUpsell: Bool
    /// Bu video bir kerelik "ilk videon bizden" hakkıyla filigransız çıktı mı.
    /// Öyleyse asıl Pro daveti BURADA yapılır: kullanıcı emeğinin sonucunu tam
    /// ekran görmüş, sevmiş ve neyi kaybedeceğini artık biliyor.
    var gotFirstFreeExport: Bool = false
    /// Ekrandaki video FİLİGRANLI mı çıktı (export anındaki karar). Kullanıcı
    /// bu ekrandan Pro'ya geçerse elindeki video hâlâ filigranlıdır; o zaman
    /// "Filigransız yeniden oluştur" düğmesi gösterilir.
    var isWatermarked: Bool = false
    /// Pro daveti bu ekranın KENDİ sheet'inde açılır (bkz. `sheet`); çağırana
    /// yalnız haber verilir (analitik).
    let onUpgrade: () -> Void
    /// "Filigransız yeniden oluştur": sonuç ekranını kapatıp aynı işi yeniden
    /// dışa aktarır. Yalnız kullanıcı dokununca çağrılır.
    var onRecreate: () -> Void = {}
    let onEditAgain: () -> Void
    let onNewVideo: () -> Void
    /// Videonun üstüne canlı çizilecek katman (simulator montaj önizlemesinde
    /// metin overlay'i). Oynatıcıyı bu ekran kurduğu için closure'a o verilir.
    @ViewBuilder var overlay: (AVPlayer) -> Overlay

    @Environment(\.dismiss) private var dismiss
    /// Farklı orandaki çıktılar buraya eklenir (kullanıcının kütüphanesi).
    @EnvironmentObject private var exports: ExportLibrary
    @State private var player: AVPlayer?
    /// Hangi oran hazırlanıyor (nil = yok).
    @State private var reframing: AspectReframer.Preset?
    /// EKRANDA gösterilen oran (nil = şablonun kendi 9:16 çıktısı).
    @State private var activePreset: AspectReframer.Preset?
    /// Üretilmiş oranların kütüphanedeki KALICI dosyaları. Aynı oranı ikinci
    /// kez seçmek yeniden render değil, eldekine geçiş demek.
    @State private var reframedURLs: [String: URL] = [:]
    @State private var loopToken: NSObjectProtocol?
    @State private var isSaving = false
    @State private var saveMessage: String?
    @State private var savedToPhotos = false
    /// Açık modal. TEK sheet var (paylaşım ve paywall aynı enum üzerinden):
    /// aynı view'a iki `.sheet` takmak SwiftUI'da yanlış içeriği açabiliyor
    /// (bkz. `EditorView.sheet`).
    @State private var sheet: ResultSheet?
    /// Başlık ve düğmeler videodan sonra belirsin — anı bir "sonuç" gibi
    /// göstermenin en ucuz yolu.
    @State private var revealed = false

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 14) {
                banner
                    .opacity(revealed ? 1 : 0)
                    .offset(y: revealed ? 0 : -8)

                Group {
                    if let player {
                        PlayerScrubView(player: player, duration: duration,
                                        accentHex: accentHex) { overlay(player) }
                    } else {
                        Color.black
                    }
                }
                // Oran seçiliyse SAHNE de o orana geçer — kullanıcı neyi
                // paylaşacağını görmeden seçmiş olmasın.
                .aspectRatio(shownRatio, contentMode: .fit)
                .clipShape(RoundedRectangle(cornerRadius: 20))
                .frame(maxHeight: .infinity)

                if let saveMessage {
                    Text(saveMessage)
                        .font(.system(size: 12))
                        .foregroundStyle(.white.opacity(0.7))
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 24)
                        .transition(.opacity)
                }

                actions
                    .opacity(revealed ? 1 : 0)
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 10)
        }
        .overlay(alignment: .topTrailing) { closeButton }
        .preferredColorScheme(.dark)
        .sheet(item: $sheet) { sheet in
            switch sheet {
            case .share:
                ShareSheet(items: [shownURL])
            case .paywall:
                // Paywall BU ekranın üstünde açılır: "Şimdi değil" kullanıcıyı
                // videosuna geri getirir, editöre düşürmez. Pro açılınca
                // paywall kendini kapatır (bkz. `PaywallView`).
                PaywallView(reason: String(localized: "Filigransız dışa aktarım Pro'da"))
            }
        }
        .onAppear { play(shownURL) }
        // Oran değişince oynatıcı da değişir: Kaydet/Paylaş ile ekrandaki
        // görüntü ASLA farklı dosyayı göstermesin.
        .onChange(of: shownURL) { _, target in play(target) }
        .onDisappear { stop() }
    }

    /// Ekranın (oynatıcının, Kaydet'in, Paylaş'ın) hedefi. Seçili oran yoksa
    /// şablonun kendi 9:16 çıktısı.
    private var shownURL: URL {
        activePreset.flatMap { reframedURLs[$0.rawValue] } ?? url
    }

    private var shownRatio: Double { activePreset?.ratio ?? 9.0 / 16.0 }

    // MARK: - Parçalar

    private var banner: some View {
        HStack(spacing: 9) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 19))
                .foregroundStyle(Color(hex: accentHex))
            VStack(alignment: .leading, spacing: 1) {
                Text(gotFirstFreeExport ? "İlk videon hazır" : "Videon hazır")
                    .font(.system(size: 17, weight: .bold))
                Text("Videolarım'a kaydedildi")
                    .font(.system(size: 12))
                    .foregroundStyle(.white.opacity(0.55))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.leading, 4)
        .padding(.trailing, 52)   // sağ üstteki kapatma düğmesine yer
    }

    private var actions: some View {
        VStack(spacing: 10) {
            HStack(spacing: 10) {
                Button { save() } label: {
                    Group {
                        if isSaving {
                            ProgressView().tint(.white)
                        } else {
                            Label(savedToPhotos ? "Kaydedildi" : "Kaydet",
                                  systemImage: savedToPhotos
                                    ? "checkmark" : "square.and.arrow.down")
                        }
                    }
                    .font(.system(size: 16, weight: .semibold))
                    .frame(maxWidth: .infinity).padding(.vertical, 15)
                }
                .background(.white.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                .foregroundStyle(.white)
                .disabled(isSaving)

                Button {
                    Haptics.tap()
                    Analytics.shared.log(.videoShared(templateID: templateID))
                    sheet = .share
                } label: {
                    Label("Paylaş", systemImage: "square.and.arrow.up")
                        .font(.system(size: 16, weight: .semibold))
                        .frame(maxWidth: .infinity).padding(.vertical, 15)
                }
                .background(Color(hex: accentHex), in: RoundedRectangle(cornerRadius: 14))
                .foregroundStyle(.black)
            }

            aspectRow

            if showsProUpsell {
                if gotFirstFreeExport {
                    firstFreeCard
                } else {
                    // Filigranı kaldırmanın en doğal anı: kullanıcı filigranlı
                    // videosunu ilk kez tam ekran gördüğü an.
                    Button {
                        Haptics.tap()
                        sheet = .paywall
                        onUpgrade()
                    } label: {
                        HStack(spacing: 7) {
                            Image(systemName: "crown.fill").font(.system(size: 11))
                            Text("Filigranı kaldır").font(.system(size: 13, weight: .semibold))
                        }
                        .foregroundStyle(Color(hex: "#F2C14E"))
                        .padding(.vertical, 8).padding(.horizontal, 16)
                        .background(Color(hex: "#F2C14E").opacity(0.12), in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            } else if isWatermarked {
                // Kullanıcı artık Pro ama ekrandaki video filigranlı çıkmıştı
                // (Pro'yu bu ekrandan aldı). "Filigranı kaldır"ın yerini
                // sözünü tutan düğme alır. Kendiliğinden BAŞLAMAZ: yeniden
                // oluşturmak zaman alır, karar kullanıcının.
                Button {
                    Haptics.tap()
                    onRecreate()
                } label: {
                    HStack(spacing: 7) {
                        Image(systemName: "arrow.clockwise").font(.system(size: 11, weight: .semibold))
                        Text("Filigransız yeniden oluştur").font(.system(size: 13, weight: .semibold))
                    }
                    .foregroundStyle(.black)
                    .padding(.vertical, 9).padding(.horizontal, 18)
                    .background(Color(hex: "#F2C14E"), in: Capsule())
                }
                .buttonStyle(.plain)
            }

            // MÜZİK İPUCU. Üçüncü parti bir editör kullanıcıya popüler şarkı
            // VEREMEZ: o lisans Instagram/TikTok'a aittir ve yalnız kendi
            // platformlarında çalınırken geçerlidir. Ama kullanıcı videoyu
            // oraya yükledikten SONRA lisanslı şarkıyı kendisi ekleyebilir —
            // erişebileceği en iyi müzik bu. Rakiplerin çoğu bunu söylemiyor.
            HStack(spacing: 7) {
                Image(systemName: "music.note").font(.system(size: 10))
                Text("İstediğin şarkıyı Instagram veya TikTok'a yükledikten sonra ekleyebilirsin")
                    .font(.system(size: 11))
                    .multilineTextAlignment(.leading)
            }
            .foregroundStyle(.white.opacity(0.45))
            .padding(.horizontal, 8)

            HStack(spacing: 20) {
                Button {
                    Haptics.tap()
                    onEditAgain()
                } label: {
                    Label("Düzenlemeye dön", systemImage: "slider.horizontal.3")
                }
                Button {
                    Haptics.tap()
                    onNewVideo()
                } label: {
                    Label("Yeni video", systemImage: "square.grid.2x2")
                }
            }
            .font(.system(size: 13, weight: .medium))
            .foregroundStyle(.white.opacity(0.6))
            .buttonStyle(.plain)
        }
    }

    /// İLK VİDEO HEDİYESİ + asıl Pro daveti.
    ///
    /// Huninin can alıcı noktası burası: kullanıcı emeğinin sonucunu tam ekran
    /// izledi, sevdi ve elindeki videoda filigran YOK. Hediyeyi açıkça söylemek
    /// iki işi birden yapıyor — kullanıcı neden bu videonun temiz olduğunu
    /// anlıyor ve sonrakinin ne olacağını sürpriz yaşamadan öğreniyor. Teklif
    /// bu yüzden burada, ilk dokunuşta değil.
    private var firstFreeCard: some View {
        VStack(spacing: 8) {
            HStack(spacing: 7) {
                Image(systemName: "gift.fill").font(.system(size: 12))
                Text("İlk videon filigransız")
                    .font(.system(size: 14, weight: .bold))
            }
            .foregroundStyle(Color(hex: "#F2C14E"))

            Text("Bundan sonraki videolarına küçük bir filigran eklenecek. Pro'da hepsi filigransız kalır.")
                .font(.system(size: 12))
                .foregroundStyle(.white.opacity(0.6))
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)

            Button {
                Haptics.tap()
                sheet = .paywall
                onUpgrade()
            } label: {
                HStack(spacing: 7) {
                    Image(systemName: "crown.fill").font(.system(size: 11))
                    Text("Pro'ya geç").font(.system(size: 13, weight: .semibold))
                }
                .foregroundStyle(.black)
                .padding(.vertical, 9).padding(.horizontal, 18)
                .background(Color(hex: "#F2C14E"), in: Capsule())
            }
            .buttonStyle(.plain)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 12).padding(.horizontal, 14)
        .background(Color(hex: "#F2C14E").opacity(0.10),
                    in: RoundedRectangle(cornerRadius: 14))
        .overlay(RoundedRectangle(cornerRadius: 14)
            .stroke(Color(hex: "#F2C14E").opacity(0.35), lineWidth: 1))
    }

    /// ORAN SEÇİCİ. Şablonlar 9:16 (hikâye) için tasarlandı, ama kullanıcı aynı
    /// işi gönderi ve kare olarak da paylaşmak istiyor. Tasarımı yeniden dizmek
    /// yerine biten video yeni kadraja oturtuluyor; artan alanı kendi bulanık
    /// kopyası dolduruyor (bkz. AspectReframer) — tasarım hiç bozulmuyor.
    ///
    /// Bu satır eskiden yalnızca ÜRETİYORDU: "Videolarım'a eklendi" yazıyor ama
    /// ekrandaki oynatıcı 9:16 kalıyor, altındaki Kaydet/Paylaş da 9:16 dosyayı
    /// veriyordu. Kullanıcı 4:5 seçtiğini sanıp hikâye videosunu paylaşıyordu —
    /// yani düğme sessizce YANLIŞ dosyayı gönderiyordu. Artık seçim ekranı
    /// değiştirir, "Hikâye 9:16" da bir seçenektir ve geri dönülebilir.
    private var aspectRow: some View {
        HStack(spacing: 8) {
            Image(systemName: "aspectratio")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.45))
            Text("Oran:")
                .font(.system(size: 11))
                .foregroundStyle(.white.opacity(0.45))
            aspectChip(nil)
            ForEach(AspectReframer.Preset.allCases, id: \.rawValue) { preset in
                aspectChip(preset)
            }
        }
    }

    private func aspectChip(_ preset: AspectReframer.Preset?) -> some View {
        let isActive = activePreset == preset
        return Button {
            Haptics.select()
            select(preset)
        } label: {
            HStack(spacing: 5) {
                if preset != nil, reframing == preset {
                    ProgressView().tint(.black).scaleEffect(0.55)
                }
                Text(Self.title(for: preset))
                    .font(.system(size: 11, weight: .semibold))
            }
            .foregroundStyle(isActive ? .black : .white.opacity(0.9))
            .padding(.horizontal, 10).padding(.vertical, 6)
            .background(isActive ? AnyShapeStyle(Color(hex: accentHex))
                                 : AnyShapeStyle(.white.opacity(0.12)),
                        in: Capsule())
        }
        .buttonStyle(.plain)
        .disabled(reframing != nil)
    }

    static func title(for preset: AspectReframer.Preset?) -> String {
        switch preset {
        case .none: return String(localized: "Hikâye 9:16")
        case .post: return String(localized: "Gönderi 4:5")
        case .square: return String(localized: "Kare 1:1")
        }
    }

    /// Oran seçimi: eldeki çıktı varsa ANINDA geçer, yoksa üretir.
    private func select(_ preset: AspectReframer.Preset?) {
        guard reframing == nil else { return }
        // Yeni dosyaya geçiliyor: "Fotoğraflar'a kaydedildi" durumu bu dosya
        // için geçerli değil.
        savedToPhotos = false
        saveMessage = nil
        guard let preset else {
            activePreset = nil
            return
        }
        if reframedURLs[preset.rawValue] != nil {
            activePreset = preset
            return
        }
        reframe(preset)
    }

    /// Videoyu istenen orana çevirip kütüphaneye ekler ve ekranı ona geçirir.
    private func reframe(_ preset: AspectReframer.Preset) {
        reframing = preset
        Task {
            let output = FileManager.default.temporaryDirectory
                .appendingPathComponent("reframe-\(UUID().uuidString)-\(preset.fileSuffix).mp4")
            let stored = await renderAndStore(preset, at: output)
            try? FileManager.default.removeItem(at: output)
            if let stored {
                reframedURLs[preset.rawValue] = stored
                activePreset = preset
                Haptics.success()
                withAnimation {
                    saveMessage = String(localized: "\(Self.title(for: preset)) çıktısı Videolarım'a eklendi")
                }
            } else {
                Haptics.warning()
                withAnimation {
                    saveMessage = String(localized: "Bu oran hazırlanamadı. Tekrar dener misin?")
                }
            }
            reframing = nil
        }
    }

    /// Yeni oranı üretip kütüphaneye yazar; dönen URL KALICI kopyanın yeri.
    /// Ekranın oynattığı/paylaştığı dosya bu olmalı — geçici dosya hemen
    /// siliniyor, oynatıcının elinde kalırsa video ortadan kaybolur.
    private func renderAndStore(_ preset: AspectReframer.Preset,
                                at output: URL) async -> URL? {
        do {
            _ = try await AspectReframer.render(source: url, preset: preset,
                                                outputURL: output)
            let seconds = try await AVURLAsset(url: output).load(.duration).seconds
            guard let item = exports.add(
                videoAt: output, templateID: templateID,
                templateName: "\(templateName) · \(Self.title(for: preset))",
                duration: seconds)
            else { return nil }
            return exports.videoURL(item)
        } catch {
            return nil
        }
    }

    private var closeButton: some View {
        Button {
            Haptics.tap()
            onEditAgain()
        } label: {
            Image(systemName: "xmark")
                .font(.system(size: 14, weight: .bold))
                .foregroundStyle(.white.opacity(0.9))
                .frame(width: 34, height: 34)
                .background(.white.opacity(0.14), in: Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Kapat"))
        .padding(.trailing, 18)
        .padding(.top, 10)
    }

    // MARK: - Oynatma / kaydetme

    /// Oynatıcıyı verilen dosyaya kurar (döngüde). Oran değiştiğinde de
    /// çağrılır: döngü gözlemcisi item'a bağlı olduğu için oynatıcıyı baştan
    /// kurmak, aynı oynatıcıya yeni item vermekten daha güvenli.
    private func play(_ target: URL) {
        stop()
        let item = AVPlayer(url: target)
        item.actionAtItemEnd = .none
        loopToken = NotificationCenter.default.addObserver(
            forName: .AVPlayerItemDidPlayToEndTime,
            object: item.currentItem, queue: .main) { _ in
                item.seek(to: .zero)
                item.play()
            }
        player = item
        item.play()
        // Kutlama YALNIZ ilk kurulumda: oran değiştirmek bir "sonuç anı"
        // değil, bir gözden geçirme.
        guard !revealed else { return }
        Haptics.success()
        withAnimation(.easeOut(duration: 0.35).delay(0.1)) { revealed = true }
    }

    private func stop() {
        player?.pause()
        if let loopToken { NotificationCenter.default.removeObserver(loopToken) }
        loopToken = nil
    }

    private func save() {
        isSaving = true
        saveMessage = nil
        Task {
            let outcome = await PhotoSaver.save(videoAt: shownURL)
            isSaving = false
            savedToPhotos = outcome == .saved
            outcome == .saved ? Haptics.success() : Haptics.warning()
            withAnimation { saveMessage = PhotoSaver.message(for: outcome) }
        }
    }
}

/// Sonuç ekranının açabildiği modallar (bkz. `ExportResultView.sheet`).
/// Generic view'ın DIŞINDA: içeride tanımlansa her `Overlay` türü için ayrı
/// bir tür olurdu.
private enum ResultSheet: String, Identifiable {
    case share, paywall
    var id: String { rawValue }
}

extension ExportResultView where Overlay == EmptyView {
    init(url: URL, templateID: String, templateName: String, duration: Double,
         accentHex: String, showsProUpsell: Bool, gotFirstFreeExport: Bool = false,
         isWatermarked: Bool = false,
         onUpgrade: @escaping () -> Void,
         onRecreate: @escaping () -> Void = {},
         onEditAgain: @escaping () -> Void, onNewVideo: @escaping () -> Void) {
        self.init(url: url, templateID: templateID, templateName: templateName,
                  duration: duration, accentHex: accentHex,
                  showsProUpsell: showsProUpsell,
                  gotFirstFreeExport: gotFirstFreeExport,
                  isWatermarked: isWatermarked, onUpgrade: onUpgrade,
                  onRecreate: onRecreate,
                  onEditAgain: onEditAgain, onNewVideo: onNewVideo) { _ in EmptyView() }
    }
}
