enum VerificationMode: String, CaseIterable, Sendable {
    case transfer
    case source
    case sourceAndDestination

    var title: String {
        switch self {
        case .transfer:
            return "Transfer"
        case .source:
            return "Source"
        case .sourceAndDestination:
            return "Source & Destination"
        }
    }

    var detail: String {
        switch self {
        case .transfer:
            return "Fastest. Checksums the source while copying and checks destination file sizes. Nothing is read back, so card or reader errors can go unnoticed. Don't use if you'll erase the card."
        case .source:
            return "Recommended. Reads the source a second time and compares checksums to rule out card or reader errors. Destination file sizes are checked."
        case .sourceAndDestination:
            return "Most thorough. Also reads every destination back and compares its checksum with the source. Takes roughly twice as long."
        }
    }
}
