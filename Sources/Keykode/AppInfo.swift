import Foundation

enum AppInfo {
    static let name = "Keykode"
    static let version = "1.0.0"

    static var build: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "0"
    }
}
