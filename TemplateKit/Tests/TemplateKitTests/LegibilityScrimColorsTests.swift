#if canImport(QuartzCore)
import XCTest
import CoreGraphics
// `@testable` DEĞİL: uygulama bu API'yi paket dışından çağırıyor; public
// olmaktan çıkarsa bu dosya derlenmesin.
import TemplateKit

/// `TemplateLayerBuilder.legibilityScrimColors` — editörün durağan önizlemesi
/// export'la aynı okunabilirlik hapını bu sözlükten çizer.
///
/// Kilit DEPODAKİ şablonlar üzerinde (bkz. `TextLegibilityTests`
/// `testScrimTargetsOnShippedTemplates` gerekçesi): yapay şablonda gerçek
/// geometri yok.
final class LegibilityScrimColorsTests: XCTestCase {

    func testScrimColorsOnShippedTemplates() throws {
        // Klasik şablon: fotoğrafın üstündeki iki beyaz başlık hap alır, opak
        // beyaz kartın üstündeki satırlar almaz.
        let priceList = try TemplateLayerBuilder.legibilityScrimColors(
            template: template("price-list-01"), edits: UserEdits())
        // Açık yazı → siyah %45.
        XCTAssertEqual(priceList["salon"]?.alpha ?? 0, 0.45, accuracy: 0.001,
                       "fotoğrafın üstündeki başlık hap rengi almadı")
        XCTAssertEqual(priceList["salon"]?.components?.first ?? 1, 0, accuracy: 0.001)
        XCTAssertNotNil(priceList["kicker"])
        for id in ["name0", "dur0", "price0", "book"] {
            XCTAssertNil(priceList[id], "opak kartın üstündeki '\(id)' hap rengi aldı")
        }

        // Montaj şablonu: süre çağırandan DEĞİL şablondan gelir — bağlam süresi
        // 0 olsaydı (önizlemenin bağlamı) bu sözlük boş çıkardı.
        let sale = try template("sale-promo-01")
        let colors = TemplateLayerBuilder.legibilityScrimColors(template: sale,
                                                                edits: UserEdits())
        XCTAssertEqual(colors["headline"]?.alpha ?? 0, 0.45, accuracy: 0.001)
        // Medyanın üstünde ama OPAK hapın içinde: zemin bilinir, hap yok.
        XCTAssertNil(colors["badge"])
        XCTAssertNil(colors["cta"])

        // Renk, metnin ekrandaki GERÇEK renginden türetilir: kullanıcı başlığı
        // koyu yaparsa hap beyaz %60'a döner.
        let dark = TemplateLayerBuilder.legibilityScrimColors(
            template: sale,
            edits: UserEdits(textStyles: ["headline": TextStyleOverride(colorHex: "#101010")]))
        XCTAssertEqual(dark["headline"]?.alpha ?? 0, 0.60, accuracy: 0.001)
        XCTAssertEqual(dark["headline"]?.components?.first ?? 0, 1, accuracy: 0.001)
    }

    private func template(_ id: String) throws -> Template {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // TemplateKitTests
            .deletingLastPathComponent()   // Tests
            .deletingLastPathComponent()   // TemplateKit
            .deletingLastPathComponent()   // repo
        return try JSONDecoder().decode(
            Template.self,
            from: Data(contentsOf: root.appendingPathComponent("templates/\(id).json")))
    }
}
#endif
