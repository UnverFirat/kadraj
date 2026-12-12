#if canImport(AVFoundation) && canImport(QuartzCore)
import XCTest
import AVFoundation
import CoreGraphics
@testable import TemplateKit

/// Montaj (schema 2) şablonunun GERÇEK iki geçişli export'u, uçtan uca.
///
/// Simülatör bu çıktıyı hiç üretmiyor (2. geçiş orada atlanıyor); diğer
/// testler de ya yalnız 1. geçişi (`MontageComposer`) ya da sahnesiz şablonu
/// ölçüyor. Kataloğun çoğunun kullandığı yolda "metin videoya yakıldı mı"
/// sorusunun tek otomatik bekçisi bu test.
final class MontageExportTests: XCTestCase {

    /// Depodaki bir montaj şablonu iki kez export edilir: kendi metinleriyle
    /// ve tüm metinler boşaltılmış olarak. Aynı karede fark YALNIZ başlığın
    /// kutusunda olmalı — metin yakılmıyorsa iki kare aynı çıkar.
    func testShippedMontageTemplateExportsWithBurnedInText() async throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("montage-export-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let repository = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
        let template = try JSONDecoder().decode(Template.self, from: Data(
            contentsOf: repository.appendingPathComponent("templates/reel-collage-01.json")))
        try TemplateValidator.validate(template)
        XCTAssertFalse(template.scenes?.isEmpty ?? true, "şablon montaj değil")

        // Sentetik medya: tüm slotlara aynı kısa gri gradyan klip (gerçek video
        // decode yolu). Orta gri — beyaz başlık da koyu hapı da fark yaratır.
        let clip = root.appendingPathComponent("clip.mp4")
        try await ProbeClip.write(at: clip, size: CGSize(width: 180, height: 320),
                                  seconds: 4, fps: 30) { _, x, y, width, height in
            UInt8(70 + 80 * (x + y) / (width + height))
        }
        func export(texts: [String: String], to name: String) async throws -> URL {
            var edits = UserEdits(textOverrides: texts)
            let videos = template.mediaSlots.map { slot -> TemplateExporter.VideoInput in
                edits.slots[slot.slot] = SlotAssignment(assetIdentifier: clip.path, kind: .video)
                return .init(asset: AVURLAsset(url: clip), slotIndex: slot.slot)
            }
            // Ses ve filigran yok: ölçüm yalnız metni görsün, test kısa sürsün.
            return try await TemplateExporter().export(TemplateExporter.Request(
                template: template, edits: edits, videos: videos, includeWatermark: false,
                workDirectory: root, outputURL: root.appendingPathComponent(name)))
        }
        let defaults = template.defaultTexts(languageCode: "tr")
        let withText = try await export(texts: defaults, to: "text.mp4")
        let withoutText = try await export(texts: defaults.mapValues { _ in "" }, to: "blank.mp4")

        // 1) Oynatılabilir, kanvas boyutunda, şablon süresinde bir video.
        let asset = AVURLAsset(url: withText)
        let playable = try await asset.load(.isPlayable)
        let seconds = try await asset.load(.duration).seconds
        let track = try await asset.loadTracks(withMediaType: .video).first
        let size = try await XCTUnwrap(track, "video izi yok").load(.naturalSize)
        XCTAssertTrue(playable)
        XCTAssertEqual(size, CGSize(width: template.canvas.width, height: template.canvas.height))
        XCTAssertEqual(seconds, template.totalDuration, accuracy: 0.2)

        // 2) Metin gerçekten yakılmış: 2. sahnenin başlığı, penceresinin ortasında
        //    (giriş animasyonu bitmiş, sahne geçişi başlamamış).
        let headline = try XCTUnwrap(template.flattenedLayersForRender(edits: UserEdits())
            .first { $0.id == "headline" })
        let window = headline.timing.window(templateDuration: template.totalDuration)
        let time = (window.start + window.end) / 2
        let framed = try await Self.grayFrame(of: withText, at: time)
        let bare = try await Self.grayFrame(of: withoutText, at: time)
        XCTAssertEqual(framed.width, bare.width)
        /// Normalize kutu içindeki ortalama mutlak gri farkı (0-1).
        func difference(in rect: NormalizedRect) -> Double {
            let columns = Int(rect.minX * Double(framed.width))..<Int(rect.maxX * Double(framed.width))
            let rows = Int(rect.minY * Double(framed.height))..<Int(rect.maxY * Double(framed.height))
            var total = 0
            for y in rows {
                for x in columns {
                    let index = y * framed.width + x
                    total += abs(Int(framed.pixels[index]) - Int(bare.pixels[index]))
                }
            }
            return Double(total) / Double(columns.count * rows.count) / 255
        }
        let onText = difference(in: headline.frame)
        // Kontrol: o anda hiçbir metnin olmadığı üst yarı.
        let awayFromText = difference(in: NormalizedRect(x: 0.5, y: 0.25, width: 1, height: 0.5))
        XCTAssertGreaterThan(onText, 0.05, "başlık kutusunda fark yok — metin videoya yakılmamış")
        XCTAssertLessThan(awayFromText, 0.01, "metinsiz bölge de değişmiş — fark metinden gelmiyor")
    }

    /// Videonun `seconds` anındaki karesi, 8 bit gri (ilk satır = üst).
    private static func grayFrame(of url: URL, at seconds: Double) async throws
        -> (pixels: [UInt8], width: Int, height: Int) {
        let generator = AVAssetImageGenerator(asset: AVURLAsset(url: url))
        generator.requestedTimeToleranceBefore = .zero
        generator.requestedTimeToleranceAfter = .zero
        let image = try await generator.image(
            at: CMTime(seconds: seconds, preferredTimescale: 600)).image
        var pixels = [UInt8](repeating: 0, count: image.width * image.height)
        let context = try XCTUnwrap(CGContext(
            data: &pixels, width: image.width, height: image.height, bitsPerComponent: 8,
            bytesPerRow: image.width, space: CGColorSpaceCreateDeviceGray(),
            bitmapInfo: CGImageAlphaInfo.none.rawValue))
        context.draw(image, in: CGRect(x: 0, y: 0, width: image.width, height: image.height))
        return (pixels, image.width, image.height)
    }
}
#endif
