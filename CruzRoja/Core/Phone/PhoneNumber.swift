import Foundation

/// Mexican 10-digit phone numbers: cleaning, checking, showing and calling.
enum PhoneNumber {
    static func digits(_ text: String) -> String {
        String(text.filter { $0.isASCII && $0.isNumber })
    }

    static func isValid(_ text: String) -> Bool {
        digits(text).count == 10
    }

    // 8112345678 -> 81 1234 5678; anything else is shown as typed
    static func formatted(_ text: String) -> String {
        let d = Array(digits(text))
        guard d.count == 10 else { return text }
        return "\(String(d[0..<2])) \(String(d[2..<6])) \(String(d[6..<10]))"
    }

    static func callURL(_ number: String) -> URL? {
        let digits = digits(number)
        return digits.isEmpty ? nil : URL(string: "tel://\(digits)")
    }
}

/// Numbers the app calls or texts.
enum EmergencyNumbers {
    static let emergency = "911"
    // Línea de la Vida, free and open 24 hours in Mexico
    static let crisisLine = "8009112000"
    static let crisisLineLabel = "800 911 2000"
    // Cruz Roja Monterrey, Nuevo León: 24 h ambulance line, dialed after sending a report
    static let cruzRojaMonterrey = "8114771477"
}
