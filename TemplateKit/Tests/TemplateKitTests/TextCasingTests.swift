import XCTest
@testable import TemplateKit

/// `allCaps` metinler: "135 m²" yazan emlakçı videoda "135 M²" görüyordu.
/// Birim token'ı küçük kalmalı, geri kalan locale kurallarıyla büyümeli.
final class TextCasingTests: XCTestCase {

    private let tr = Locale(identifier: "tr_TR")
    private let en = Locale(identifier: "en_US")

    func testSquareMetreStaysLowercaseWithAndWithoutSpace() {
        for locale in [tr, en] {
            XCTAssertEqual(TextCasing.uppercased("135 m²", locale: locale), "135 m²")
            XCTAssertEqual(TextCasing.uppercased("135m²", locale: locale), "135m²")
            XCTAssertEqual(TextCasing.uppercased("m²", locale: locale), "m²")
        }
    }

    func testRealEstateLineKeepsLocaleRules() {
        XCTAssertEqual(TextCasing.uppercased("3+1 · 120 m² bahçeli", locale: tr),
                       "3+1 · 120 m² BAHÇELİ")
        XCTAssertEqual(TextCasing.uppercased("3+1 · 120 m² bahçeli", locale: en),
                       "3+1 · 120 m² BAHÇELI")
    }

    func testOtherMetricUnitsStayLowercase() {
        XCTAssertEqual(TextCasing.uppercased("depo 12 m³, arsa 2 km²", locale: tr),
                       "DEPO 12 m³, ARSA 2 km²")
        XCTAssertEqual(TextCasing.uppercased("40 cm² / 5mm² panel", locale: en),
                       "40 cm² / 5mm² PANEL")
    }

    /// Birim harfleri bir SÖZCÜĞÜN içindeyse normal büyür.
    func testWordsAreNotMistakenForUnits() {
        XCTAssertEqual(TextCasing.uppercased("mimar", locale: tr), "MİMAR")
        XCTAssertEqual(TextCasing.uppercased("mimar", locale: en), "MIMAR")
        XCTAssertEqual(TextCasing.uppercased("film izle", locale: tr), "FİLM İZLE")
        // Önünde harf var: birim değil.
        XCTAssertEqual(TextCasing.uppercased("hm²", locale: en), "HM²")
        // Arkasında harf var: birim değil.
        XCTAssertEqual(TextCasing.uppercased("m²x", locale: en), "M²X")
    }

    /// Birim yoksa davranış eskisiyle (locale'li `uppercased(with:)`) birebir.
    func testWithoutUnitsMatchesPlainUppercasing() {
        for text in ["Düğünümüze bekleriz", "istanbul", "straße", ""] {
            for locale in [tr, en] {
                XCTAssertEqual(TextCasing.uppercased(text, locale: locale),
                               text.uppercased(with: locale))
            }
        }
    }
}
