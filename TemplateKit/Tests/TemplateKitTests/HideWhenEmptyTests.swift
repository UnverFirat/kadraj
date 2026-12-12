import XCTest
@testable import TemplateKit
#if canImport(QuartzCore)
import QuartzCore
#endif

/// Kullanıcı rozetin yazısını silince arkasındaki hap export'ta boş kalıyordu
/// (`daily-special-01`, test kullanıcısı). Şekil `hideWhenEmpty` ile metnine
/// bağlanır; metin boşsa şekil çizilmez.
final class HideWhenEmptyTests: XCTestCase {

    private var repoTemplates: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent().deletingLastPathComponent()
            .deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("templates")
    }

    private func load(_ id: String) throws -> Template {
        let data = try Data(contentsOf: repoTemplates.appendingPathComponent("\(id).json"))
        return try JSONDecoder().decode(Template.self, from: data)
    }

    private func renderIDs(_ template: Template, badgeText: String?) -> [String] {
        var edits = UserEdits()
        if let badgeText { edits.textOverrides["badge-text"] = badgeText }
        return template.flattenedLayersForRender(edits: edits).map(\.id)
    }

    func testDailySpecialBadgeIsSkippedWhenTextIsEmpty() throws {
        let template = try load("daily-special-01")
        XCTAssertFalse(renderIDs(template, badgeText: "").contains("badge"))
        XCTAssertFalse(renderIDs(template, badgeText: "  \n ").contains("badge"),
                       "yalnız boşluk da boş sayılmalı")
    }

    func testDailySpecialBadgeIsDrawnWhenTextIsPresent() throws {
        let template = try load("daily-special-01")
        XCTAssertTrue(renderIDs(template, badgeText: nil).contains("badge"),
                      "varsayılan metinle rozet çizilmeli (posterler değişmez)")
        XCTAssertTrue(renderIDs(template, badgeText: "BUGÜN").contains("badge"))
        // Başka bir metni silmek rozete dokunmaz.
        var edits = UserEdits(textOverrides: ["dish": ""])
        edits.textOverrides["badge-text"] = "BUGÜN"
        XCTAssertTrue(template.flattenedLayersForRender(edits: edits).map(\.id).contains("badge"))
    }

    /// Editörün durağan önizlemesi (`TemplatePreview`) aynı fonksiyonu çağırır.
    func testPreviewRuleMatchesEngine() throws {
        let template = try load("daily-special-01")
        let badge = try XCTUnwrap(template.layers.first { $0.id == "badge" })
        for language in ["tr", "en"] {
            XCTAssertTrue(template.isHiddenByEmptyText(badge, textOverrides: ["badge-text": ""],
                                                       languageCode: language))
            XCTAssertFalse(template.isHiddenByEmptyText(badge, textOverrides: [:],
                                                        languageCode: language))
        }
    }

    #if canImport(QuartzCore)
    /// Gerçek katman ağacı: boş metinde rozetin container'ı ağaçta YOK.
    func testBuiltSceneDropsTheBadgeContainer() throws {
        let template = try load("daily-special-01")
        let context = RenderContext(
            canvasSize: CGSize(width: template.canvas.width, height: template.canvas.height),
            duration: template.totalDuration,
            palette: template.resolvedPalette())
        func build(_ text: String) -> TemplateLayerBuilder.BuiltScene {
            TemplateLayerBuilder.build(template: template,
                                       edits: UserEdits(textOverrides: ["badge-text": text]),
                                       photos: [:], context: context,
                                       prerenderedVideo: template.scenes != nil)
        }
        let accent = try XCTUnwrap(context.color("accent"))
        func accentFills(_ scene: TemplateLayerBuilder.BuiltScene) -> Int {
            (scene.root.sublayers ?? []).filter { container in
                (container.sublayers ?? []).contains { $0.backgroundColor == accent }
            }.count
        }
        let full = build("GÜNÜN")
        let empty = build("")
        XCTAssertEqual((full.root.sublayers?.count ?? 0) - (empty.root.sublayers?.count ?? 0), 1)
        XCTAssertEqual(accentFills(full) - accentFills(empty), 1,
                       "boş metinde turuncu hap hâlâ çiziliyor")
    }
    #endif

    /// Katalogdaki her `hideWhenEmpty` gerçek bir METİN katmanını göstermeli;
    /// yanlış id motorda sessizce "hiç gizleme"ye düşer.
    func testEveryShippedLinkPointsToATextLayer() throws {
        let files = try FileManager.default.contentsOfDirectory(at: repoTemplates,
                                                                includingPropertiesForKeys: nil)
            .filter { $0.pathExtension == "json" && $0.lastPathComponent != "manifest.json" }
        XCTAssertGreaterThan(files.count, 100)
        var links = 0
        for file in files {
            let template = try JSONDecoder().decode(Template.self, from: Data(contentsOf: file))
            XCTAssertNoThrow(try TemplateValidator.validate(template), file.lastPathComponent)
            for layer in (template.scenes ?? []).flatMap(\.layers) + template.layers {
                guard case .shape(let shape) = layer.content,
                      let target = shape.hideWhenEmpty else { continue }
                links += 1
                XCTAssertNotNil(template.textContent(id: target),
                                "\(template.id)/\(layer.id) → '\(target)' metin katmanı değil")
                // Varsayılan metin boş değil: posterler bu alan yüzünden değişmez.
                XCTAssertFalse(template.isHiddenByEmptyText(layer, textOverrides: [:]),
                               "\(template.id)/\(layer.id) varsayılan metinde gizleniyor")
            }
        }
        XCTAssertGreaterThan(links, 0, "katalogda hiç bağ yok — test boşa koşuyor")
    }

    func testValidatorRejectsLinkToMissingTextLayer() throws {
        var template = try load("daily-special-01")
        let index = try XCTUnwrap(template.layers.firstIndex { $0.id == "badge" })
        guard case .shape(var shape) = template.layers[index].content else {
            return XCTFail("badge bir shape değil")
        }
        shape.hideWhenEmpty = "missing"
        template.layers[index].content = .shape(shape)
        XCTAssertThrowsError(try TemplateValidator.validate(template)) { error in
            XCTAssertEqual(error as? TemplateValidationError,
                           .unknownHideWhenEmptyTarget(layerID: "badge", target: "missing"))
        }
        // Metin olmayan bir katmanı göstermek de hata.
        shape.hideWhenEmpty = "scrim-bottom"
        template.layers[index].content = .shape(shape)
        XCTAssertThrowsError(try TemplateValidator.validate(template))
    }

    /// Alan JSON'a yazılıp geri okunabilmeli (taslak/CDN gidiş-dönüşü).
    func testFieldRoundTrips() throws {
        let template = try load("daily-special-01")
        let decoded = try JSONDecoder().decode(Template.self,
                                               from: JSONEncoder().encode(template))
        XCTAssertEqual(decoded, template)
    }
}
