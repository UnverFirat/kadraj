import SwiftUI
import AVFoundation
import CoreGraphics
import TemplateKit

/// Şablonu SwiftUI ile çizen GENEL önizleme.
///
/// Neden: eski önizleme katman id'lerine ("headline", "cap0"…) göre elle
/// yazılmıştı; şablon sayısı arttıkça çoğu şablonu yanlış/boş gösteriyordu.
/// Burada şablonun KENDİ katmanları okunur — hangi şablon eklenirse eklensin
/// (CDN'den gelen dahil) galeri kartı ve editör önizlemesi doğru görünür.
///
/// Sınırlar: animasyon yok, tek bir "poster anı" çizilir (o anda sahnede olan
/// katmanlar). Gerçek çıktı her zaman `TemplateExporter`'dan gelir; bu yalnız
/// hızlı bir temsil.
///
/// İstisna METİN: metin katmanları motorun kendi `TextRasterizer`'ıyla çizilir
/// (font, satır kırma, auto-shrink, vurgu plakası export'la TEK yerleşim).
/// SwiftUI `Text` ile yaklaşık çizim, kullanıcıya export'ta olmayan bir yazı
/// gösteriyordu ve iyi stil ayarlarını geri aldırıyordu.
struct TemplatePreview: View {
    /// Metin görüntüsünün piksel yoğunluğu (ekran scale'i) — keskinlik için.
    @Environment(\.displayScale) private var displayScale

    let template: Template
    var texts: [String: String] = [:]
    /// Katman id -> kullanıcının metin stili (boyut/renk/yazı tipi).
    var textStyles: [String: TextStyleOverride] = [:]
    var photos: [Int: CGImage] = [:]
    var videos: [Int: URL] = [:]
    /// slotIndex -> kullanıcı kadrajı. Statik önizleme export'la aynı kadrajı
    /// göstermeli, yoksa kullanıcı ayarladığı çerçeveyi burada bulamıyor.
    var crops: [Int: CropTransform] = [:]
    /// Şablon süresinin hangi anı çizilsin (0-1). Varsayılan: çoğu katmanın
    /// sahnede olduğu geç an.
    var progress: Double = 0.75
    /// Medya slotu boşsa yer tutucu çiz.
    var showsPlaceholders = true
    /// Boş medya slotu NASIL görünsün.
    var placeholder: PlaceholderStyle = .scene

    enum PlaceholderStyle {
        /// Soyut bir sahne (gökyüzü + ışık + silüet). GALERİ KARTI bunu kullanır:
        /// kart, şablonun nasıl göründüğünü anlatmak için var; ortasında
        /// "resim yok" ikonu taşıyan gri bir gradyan, ürünü BOZUK gösteriyordu
        /// (posteri paketlenmemiş ~99 kart bu haldeydi). Soyut sahne şablonun
        /// kendi paletinden çizilir, yani kart hem dolu hem şablona ait görünür.
        case scene
        /// Doldurulacak yer olduğunu söyleyen ikon. EDİTÖR bunu kullanır:
        /// orada boş slot bir EKSİKTİR, gizlenmemeli.
        case hint
    }
    /// Kullanıcının seçtiği vurgu rengi (motor `paletteOverride`'ının önizleme
    /// karşılığı) — editörde renk değiştirince sahne anında güncellensin.
    var accentOverride: String?
    /// Medyanın üstündeki metne export'taki okunabilirlik hapını çiz. YALNIZ
    /// editör açar: galeri kartı şablonun TASARIMINI gösterir, hap ise
    /// kullanıcının kendi medyasına karşı bir önlemdir.
    var legibilityScrim = false

    var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let layers = visibleLayers
            let scrims = scrimColors(in: layers)
            ZStack {
                Color(hex: template.palette["background"] ?? "#000000")
                ForEach(Array(layers.enumerated()), id: \.offset) { _, layer in
                    layerView(layer, canvas: size, scrim: scrims[layer.id])
                        .frame(width: size.width * layer.frame.width,
                               height: size.height * layer.frame.height)
                        .rotationEffect(.degrees(layer.rotation))
                        .opacity(layer.opacity)
                        .position(x: size.width * layer.frame.x,
                                  y: size.height * layer.frame.y)
                }
            }
            .clipped()
        }
    }

    // MARK: - Katman seçimi

    private var time: Double { template.totalDuration * progress }

    /// Poster anında sahnede olan katmanlar (montajda o anki sahne + global).
    private var visibleLayers: [Layer] {
        var result: [Layer] = []
        if let scenes = template.scenes, !scenes.isEmpty {
            let timeline = MontageTimeline(scenes: scenes)
            let window = timeline.windows.first { time >= $0.start && time < $0.end }
                ?? timeline.windows[timeline.windows.count - 1]
            let scene = scenes[window.index]
            let local = min(max(0, time - window.start), scene.duration)
            result = scene.layers.filter {
                let w = $0.timing.window(templateDuration: scene.duration)
                return local >= w.start && local <= w.end
            }
            result += template.layers
        } else {
            result = template.layers.filter {
                let w = $0.timing.window(templateDuration: template.totalDuration)
                return time >= w.start && time <= w.end
            }
        }
        // Metni silinmiş rozetin hapı: motorla AYNI kural (export'ta da yok).
        return result.filter {
            !template.isHiddenByEmptyText($0, textOverrides: texts,
                                          languageCode: AppLanguage.code)
        }
    }

    // MARK: - Katman çizimi

    @ViewBuilder
    private func layerView(_ layer: Layer, canvas: CGSize, scrim: CGColor?) -> some View {
        switch layer.content {
        case .shape(let shape):
            let radius = canvas.height * shape.cornerRadius
            if let gradient = shape.gradient {
                RoundedRectangle(cornerRadius: radius)
                    .fill(LinearGradient(colors: [color(gradient.from), color(gradient.to)],
                                         startPoint: gradientStart(gradient.direction),
                                         endPoint: gradientEnd(gradient.direction)))
            } else {
                RoundedRectangle(cornerRadius: radius).fill(color(shape.colorRole))
            }

        case .text(let content):
            let value = resolvedText(layer: layer, content: content)
            let style = textStyles[layer.id] ?? TextStyleOverride()
            if value.isEmpty {
                // Motor boş metinde hiçbir şey çizmez (vurgu plakası dahil);
                // SwiftUI yoluna düşmek boş bir plaka bırakırdı.
                Color.clear
            } else if let image = engineTextImage(value, content: content, style: style,
                                                  layer: layer, canvas: canvas,
                                                  scrim: scrim) {
                // Görüntü kutu boyutunda üretildi ve çerçeve de kutu: germe yok
                // (motordaki `contentsGravity = .resize` ile aynı yerleşim).
                // Etiket: VoiceOver metni eskisi gibi okuyabilsin.
                Image(image, scale: 1, label: Text(value))
                    .resizable()
                    .interpolation(.high)
            } else {
                fallbackText(value, content: content, style: style, canvas: canvas)
            }

        case .mediaSlot(let slot):
            mediaView(slot: slot,
                      size: CGSize(width: canvas.width * layer.frame.width,
                                   height: canvas.height * layer.frame.height))
                .clipShape(MaskShapeView(kind: slot.mask,
                                         cornerRadius: canvas.height * slot.cornerRadius))

        case .lottie:
            // Önizlemede lottie yok — yerine hafif bir vurgu dairesi.
            Circle().fill(color("accent").opacity(0.25))
        }
    }

    @ViewBuilder
    private func mediaView(slot: MediaSlotContent, size: CGSize) -> some View {
        // Motor sırası: aspect-fill → scale → offset (bkz. CropTransform).
        let crop = crops[slot.slotIndex] ?? CropTransform()
        if let photo = photos[slot.slotIndex] {
            Image(decorative: photo, scale: 1).resizable().scaledToFill()
                .frame(width: size.width, height: size.height)
                .scaleEffect(crop.scale)
                .offset(x: crop.offsetX * size.width, y: crop.offsetY * size.height)
                .clipped()
        } else if let url = videos[slot.slotIndex] {
            VideoThumbnail(url: url)
                .frame(width: size.width, height: size.height)
                .scaleEffect(crop.scale)
                .offset(x: crop.offsetX * size.width, y: crop.offsetY * size.height)
                .clipped()
        } else if showsPlaceholders {
            switch placeholder {
            case .hint:
                ZStack {
                    LinearGradient(colors: [color("accent").opacity(0.55),
                                            color("surface").opacity(0.8)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing)
                    Image(systemName: slot.media == .video ? "play.circle" : "photo")
                        .font(.system(size: 22))
                        .foregroundStyle(.white.opacity(0.75))
                }
            case .scene:
                scenePlaceholder(slot: slot.slotIndex)
            }
        }
    }

    /// Soyut bir manzara: gökyüzü gradyanı + ışık kaynağı + iki silüet.
    /// Şablonun paletinden çizilir; slot indeksine göre kadraj kayar, böylece
    /// çok slotlu bir şablonda kolaj tekrar eden bir desene dönüşmez.
    private func scenePlaceholder(slot: Int) -> some View {
        let tint = color("accent")
        let deep = hasRole("surface") ? color("surface") : color("background")
        let shift = [0.32, 0.62, 0.46, 0.74, 0.24][abs(slot) % 5]
        return GeometryReader { geo in
            let w = geo.size.width, h = geo.size.height
            ZStack {
                LinearGradient(colors: [tint.opacity(0.75), deep.opacity(0.9)],
                               startPoint: .top, endPoint: .bottom)
                Circle()
                    .fill(.white.opacity(0.32))
                    .frame(width: w * 0.34, height: w * 0.34)
                    .blur(radius: w * 0.02)
                    .position(x: w * shift, y: h * 0.34)
                // Silüetler: alt kenardan taşan iki elips — "arazi" izlenimi.
                Ellipse()
                    .fill(deep.opacity(0.55))
                    .frame(width: w * 1.9, height: h * 0.7)
                    .position(x: w * (shift + 0.35), y: h * 1.12)
                Ellipse()
                    .fill(deep)
                    .frame(width: w * 1.7, height: h * 0.6)
                    .position(x: w * (shift - 0.45), y: h * 1.24)
            }
        }
    }

    private func hasRole(_ role: String) -> Bool {
        guard let hex = template.palette[role] else { return false }
        // Tamamen saydam bir rol (scrim uçları) renk kaynağı sayılmaz.
        return !hex.uppercased().hasSuffix("00") || hex.count == 7
    }

    // MARK: - Yardımcılar

    private func resolvedText(layer: Layer, content: TextContent) -> String {
        let raw = texts[layer.id] ?? content.default.resolved(languageCode: AppLanguage.code)
        // Motorla AYNI locale (`Locale.current`): sabit tr_TR, İngilizce
        // cihazda "mini"yi önizlemede "MİNİ", export'ta "MINI" yapıyordu.
        // Kural da motorla AYNI fonksiyon: "m²" küçük kalır (bkz. TextCasing).
        return content.allCaps ? TextCasing.uppercased(raw, locale: Locale.current) : raw
    }

    // MARK: - Metin (motorun rasterizer'ı)

    /// Motorun nokta dönüşümlerini (`rect` / `points` / `color`) AYNEN kullanmak
    /// için bağlam.
    ///
    /// Yerleşim önizleme boyutunda DEĞİL, export kanvasının nokta uzayında
    /// yapılır; yalnız piksel yoğunluğu önizlemeye göre seçilir. Neden:
    /// rasterizer'ın auto-shrink tabanı (8 pt) ve satır payı (+2 pt) mutlak
    /// noktadır — ~500 pt'lik sahnede 10 pt'ye düşen bir font neredeyse hiç
    /// küçülemez ve metin kırpılır, oysa 1920'lik export'ta aynı metin sığana
    /// kadar küçülür. Aynı uzayda yerleşince satır kırılması da birebir çıkar.
    private func engineContext(for canvas: CGSize) -> RenderContext {
        var layout = CGSize(width: template.canvas.width, height: template.canvas.height)
        if layout.width <= 0 || layout.height <= 0 {
            layout = canvas
        } else if abs(canvas.width / canvas.height - layout.width / layout.height) > 0.01 {
            // Önizleme şablonla aynı oranda değilse kutu, ekrandaki çerçevenin
            // oranını korusun; yoksa görüntü yatayda gerilir.
            layout.width = canvas.width * layout.height / canvas.height
        }
        return RenderContext(
            canvasSize: layout,
            // Yerleşim noktası başına piksel: çıkan bitmap tam olarak
            // (önizleme kutusu x ekran scale'i) piksel olur.
            displayScale: displayScale * canvas.height / layout.height,
            // Metin dönüşümleri süreyi okumuyor; montaj zaman çizelgesini
            // her tuş vuruşunda boşuna kurmayalım.
            duration: 0,
            // Motorun palet çözümü + "Renk" sekmesinin vurgu override'ı
            // (export'ta `edits.paletteOverride`).
            palette: template.resolvedPalette(
                override: accentOverride.map { ["accent": $0] }))
    }

    /// Metni motorun `TextRasterizer`'ıyla çizer. Spec,
    /// `TemplateLayerBuilder.configureText` ile aynı alanlardan kurulur; biri
    /// değişirse öbürü de değişmeli.
    ///
    /// Okunabilirlik hapı (`scrim`) çağırandan gelir — bkz. `scrimColors(in:)`;
    /// nil ise hap ve hale çizilmez.
    private func engineTextImage(_ value: String, content: TextContent,
                                 style: TextStyleOverride, layer: Layer,
                                 canvas: CGSize, scrim: CGColor?) -> CGImage? {
        guard canvas.width > 0, canvas.height > 0, displayScale > 0 else { return nil }
        let context = engineContext(for: canvas)
        // Motordaki eksik-rol yedeği (`resolvedColor`): yarı gri.
        let missingRole = CGColor(gray: 0.5, alpha: 1)

        let fontName = TextFontFamily.from(style.fontFamily)?
            .postScriptName(preservingWeightOf: content.font.name) ?? content.font.name
        let textColor = style.colorHex.flatMap(RGBAColor.init(hex:))?.cgColor
            ?? context.color(content.colorRole)
            ?? missingRole
        let highlight = content.highlightColorRole.map { context.color($0) ?? missingRole }

        let spec = TextRasterizer.Spec(
            text: value,
            fontName: fontName,
            fontSize: context.points(content.font.size)
                * TextStyleOverride.clampScale(style.scale),
            color: textColor,
            alignment: content.alignment,
            kern: context.points(content.letterSpacing),
            size: context.rect(layer.frame).size,
            scale: context.displayScale,
            highlightColor: highlight,
            scrimColor: scrim)
        return EngineTextCache.image(for: spec)
    }

    /// Katman id -> okunabilirlik hapının rengi (yoksa hap yok).
    ///
    /// Hangi metnin hap alacağına ve rengine MOTOR karar verir
    /// (`TemplateLayerBuilder.legibilityScrimColors`, export'la aynı kural);
    /// burada tahmin yok. Motorun kuralı slotun DOLU olup olmadığına bakmaz,
    /// o yüzden iki süzgeç buradadır: `legibilityScrim` kapalıyken (galeri
    /// kartı) ve metnin altındaki slotlardan biri boşken hap çizilmez — yer
    /// tutucunun üstünde hap, korunacak bir fotoğraf yokken tasarımı bozar.
    private func scrimColors(in layers: [Layer]) -> [String: CGColor] {
        guard legibilityScrim, !(photos.isEmpty && videos.isEmpty) else { return [:] }
        let edits = UserEdits(textOverrides: texts, textStyles: textStyles,
                              paletteOverride: accentOverride.map { ["accent": $0] })
        return TemplateLayerBuilder.legibilityScrimColors(template: template, edits: edits)
            .filter { id, _ in
                guard let index = layers.firstIndex(where: { $0.id == id }) else { return false }
                let slotsBelow = layers[..<index].compactMap { below -> Int? in
                    guard case .mediaSlot(let slot) = below.content,
                          below.frame.intersectionArea(layers[index].frame) > 0 else { return nil }
                    return slot.slotIndex
                }
                return !slotsBelow.isEmpty
                    && slotsBelow.allSatisfy { photos[$0] != nil || videos[$0] != nil }
            }
    }

    /// Rasterize başarısız olursa eski SwiftUI yolu — yaklaşık ama kart ya da
    /// sahne metinsiz kalmaz.
    private func fallbackText(_ value: String, content: TextContent,
                              style: TextStyleOverride, canvas: CGSize) -> some View {
        Text(value)
            .font(font(for: content, style: style, canvas: canvas))
            .tracking(canvas.height * content.letterSpacing)
            .foregroundStyle(style.colorHex.map { Color(hex: $0) }
                             ?? color(content.colorRole))
            .multilineTextAlignment(alignment(content.alignment))
            .lineLimit(max(content.maxLines, 4))
            .minimumScaleFactor(0.4)
            .padding(.horizontal, content.highlightColorRole == nil ? 0 : canvas.width * 0.015)
            .background {
                if let highlight = content.highlightColorRole {
                    RoundedRectangle(cornerRadius: canvas.height * 0.004)
                        .fill(color(highlight))
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity,
                   alignment: frameAlignment(content.alignment))
    }

    private func color(_ role: String) -> Color {
        if role == "accent", let accentOverride {
            return Color(hex: accentOverride)
        }
        return Color(hex: template.palette[role] ?? "#00000000")
    }

    /// YALNIZ `fallbackText` için. Metin fontu: kullanıcı bir aile seçtiyse
    /// motorla AYNI PostScript adı (bulunamazsa sistem fontuna düşer), yoksa
    /// şablonun tasarımına yakın bir sistem fontu.
    private func font(for content: TextContent, style: TextStyleOverride,
                     canvas: CGSize) -> Font {
        let size = canvas.height * content.font.size * TextStyleOverride.clampScale(style.scale)
        if let family = TextFontFamily.from(style.fontFamily) {
            return .custom(family.postScriptName(preservingWeightOf: content.font.name),
                           size: size)
        }
        return .system(size: size, weight: weight(content.font.name),
                       design: content.font.name.contains("Didot") ? .serif : .default)
    }

    private func weight(_ font: String) -> Font.Weight {
        if font.contains("Heavy") { return .heavy }
        if font.contains("Bold") { return font.contains("Demi") ? .semibold : .bold }
        if font.contains("Medium") { return .medium }
        return .regular
    }

    private func alignment(_ value: TemplateKit.TextAlignment) -> SwiftUI.TextAlignment {
        switch value {
        case .left: return .leading
        case .right: return .trailing
        case .center: return .center
        }
    }

    private func frameAlignment(_ value: TemplateKit.TextAlignment) -> Alignment {
        switch value {
        case .left: return .leading
        case .right: return .trailing
        case .center: return .center
        }
    }

    private func gradientStart(_ direction: String) -> UnitPoint {
        switch direction {
        case "up": return .bottom
        case "left": return .trailing
        case "right": return .leading
        case "diagonal": return .topLeading
        default: return .top
        }
    }

    private func gradientEnd(_ direction: String) -> UnitPoint {
        switch direction {
        case "up": return .top
        case "left": return .leading
        case "right": return .trailing
        case "diagonal": return .bottomTrailing
        default: return .bottom
        }
    }
}

/// Rasterize edilmiş metin görüntülerinin küçük belleği.
///
/// Neden: editör önizlemesi her tuş vuruşunda, galeri her kaydırmada yeniden
/// çizilir; değişmeyen metin kutularını `body` içinde tekrar tekrar CoreText'e
/// vermek boşa iş. Anahtar, çıktıyı belirleyen HER alanı taşır — biri eksik
/// kalırsa stil değişikliği ekrana yansımaz. Senkron: metin geç belirmesin.
private enum EngineTextCache {
    private static let cache: NSCache<NSString, CGImage> = {
        let cache = NSCache<NSString, CGImage>()
        cache.countLimit = 300
        // Yazarken her harf yeni bir anahtar üretir; eskileri bellek dolmadan
        // düşsün diye bayt sınırı da var.
        cache.totalCostLimit = 48 * 1024 * 1024
        return cache
    }()

    static func image(for spec: TextRasterizer.Spec) -> CGImage? {
        let key = self.key(for: spec)
        if let hit = cache.object(forKey: key) { return hit }
        guard let image = TextRasterizer.rasterize(spec) else { return nil }
        cache.setObject(image, forKey: key, cost: image.bytesPerRow * image.height)
        return image
    }

    private static func key(for spec: TextRasterizer.Spec) -> NSString {
        let parts: [String] = [
            spec.fontName,
            "\(spec.fontSize)",
            "\(spec.kern)",
            spec.alignment.rawValue,
            "\(spec.size.width)x\(spec.size.height)",
            "\(spec.scale)",
            colorKey(spec.color),
            spec.highlightColor.map(colorKey) ?? "-",
            spec.scrimColor.map(colorKey) ?? "-",
            // Metin SONDA: içinde ayraç geçse bile önceki alanlarla karışmaz.
            spec.text
        ]
        return parts.joined(separator: "\u{1F}") as NSString
    }

    private static func colorKey(_ color: CGColor) -> String {
        (color.components ?? []).map { "\($0)" }.joined(separator: ",")
    }
}

/// Slot maskesini SwiftUI şekline çevirir (motordaki `MaskShape` ile aynı fikir).
private struct MaskShapeView: Shape {
    let kind: MaskKind
    let cornerRadius: CGFloat

    func path(in rect: CGRect) -> Path {
        switch kind {
        case .circle:
            return Path(ellipseIn: rect)
        case .star, .heart:
            return MaskShape.path(for: kind, in: rect).map(Path.init) ?? Path(rect)
        case .rect:
            return Path(roundedRect: rect, cornerRadius: cornerRadius)
        }
    }
}

/// Video slotunun ilk karesi (galeri kartı ve editör önizlemesi için).
private struct VideoThumbnail: View {
    let url: URL
    @State private var image: Image?

    var body: some View {
        Group {
            if let image {
                image.resizable().scaledToFill()
            } else {
                Color.white.opacity(0.08)
            }
        }
        .task(id: url) {
            let asset = AVURLAsset(url: url)
            let generator = AVAssetImageGenerator(asset: asset)
            generator.appliesPreferredTrackTransform = true
            generator.maximumSize = CGSize(width: 360, height: 640)
            if let cg = try? await generator.image(at: CMTime(seconds: 0.4,
                                                              preferredTimescale: 600)).image {
                image = Image(decorative: cg, scale: 1)
            }
        }
    }
}
