enum VerificationMode: String, CaseIterable, Sendable {
    case source
    case sourceAndDestination

    var title: String {
        switch self {
        case .source:
            return "Source"
        case .sourceAndDestination:
            return "Source & Destination"
        }
    }

    var detail: String {
        switch self {
        case .source:
            return "Recommended. Reads the source twice and compares XXH64 checksums to catch card or reader errors. Destination file sizes are also checked."
        case .sourceAndDestination:
            return "Most thorough. Does everything Source does, then reads every destination back and compares its XXH64 checksum with the source. Takes about twice as long."
        }
    }
}
