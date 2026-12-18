import CryptoKit
import Foundation

enum ASCMHLC4 {
    private static let alphabet = Array("123456789ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnopqrstuvwxyz")

    static func hash(_ data: Data) -> String {
        var value = Array(SHA512.hash(data: data))
        var digits: [Character] = []

        while value.contains(where: { $0 != 0 }) {
            var quotient: [UInt8] = []
            var remainder = 0
            for byte in value {
                let current = remainder * 256 + Int(byte)
                let digit = current / 58
                remainder = current % 58
                if !quotient.isEmpty || digit != 0 {
                    quotient.append(UInt8(digit))
                }
            }
            digits.append(alphabet[remainder])
            value = quotient
        }

        let payload = String(digits.reversed())
        let paddedPayload = String(repeating: "1", count: max(0, 88 - payload.count)) + payload
        return "c4" + paddedPayload
    }
}
