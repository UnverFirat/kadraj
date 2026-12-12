import Foundation

/// `allCaps` metinlerin BÜYÜK HARFE çevrilmesi — motor, editör önizlemesi ve
/// simulator bindirmesi aynı kuralı buradan okur.
///
/// NEDEN AYRI: düz `uppercased(with:)` birim kısaltmalarını da büyütüyordu;
/// emlak ilanına "135 m²" yazan kullanıcı videoda "135 M²" görüyordu (M²
/// megametrekare demek, ilan yanlış okunur). Üç yer kendi kopyasını tutunca
/// önizleme ile export da ayrışabiliyordu.
public enum TextCasing {

    /// Metni verilen locale ile büyütür (Türkçede i → İ), ama üst simge ²/³
    /// taşıyan metrik birimleri (m², m³, cm², dm², km², mm²…) KÜÇÜK bırakır.
    ///
    /// Birim ancak TEK BAŞINA bir sözcükse korunur: önünde harf olmamalı
    /// (rakam ya da boşluk olabilir — "135m²" ve "135 m²" ikisi de), arkasında
    /// harf ya da rakam olmamalı. Böylece "mimar" gibi sözcükler normal büyür.
    public static func uppercased(_ string: String, locale: Locale = .current) -> String {
        let ranges = unitRanges(in: string)
        guard !ranges.isEmpty else { return string.uppercased(with: locale) }

        var result = ""
        var cursor = string.startIndex
        for range in ranges {
            result += string[cursor..<range.lowerBound].uppercased(with: locale)
            result += string[range]
            cursor = range.upperBound
        }
        result += string[cursor...].uppercased(with: locale)
        return result
    }

    /// Korunan birim önekleri (² / ³ öncesi). En uzunu önce denenir.
    private static let units = ["mm", "cm", "dm", "km", "m"]

    /// Korunacak birim token'larının aralıkları, soldan sağa.
    private static func unitRanges(in string: String) -> [Range<String.Index>] {
        var result: [Range<String.Index>] = []
        var index = string.startIndex
        while index < string.endIndex {
            let character = string[index]
            guard character == "²" || character == "³" else {
                index = string.index(after: index)
                continue
            }
            let after = string.index(after: index)
            defer { index = after }
            // Arkasında harf/rakam varsa (ör. "m²x") token değil.
            if after < string.endIndex,
               string[after].isLetter || string[after].isNumber { continue }
            let head = string[..<index]
            guard let unit = units.first(where: { head.hasSuffix($0) }) else { continue }
            let start = string.index(index, offsetBy: -unit.count)
            // Önünde harf varsa (ör. "Hm²", "kgm²") sözcüğün parçası, birim değil.
            if start > string.startIndex,
               string[string.index(before: start)].isLetter { continue }
            result.append(start..<after)
        }
        return result
    }
}
