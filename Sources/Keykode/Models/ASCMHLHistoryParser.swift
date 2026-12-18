import Foundation

enum ASCMHLHistoryParser {
    static func parseChain(at url: URL) throws -> [ASCMHLChainEntry] {
        let data: Data
        do {
            data = try Data(contentsOf: url)
        } catch {
            throw TransferError.ascMHLHistoryReadFailed(path: url.path, reason: error.localizedDescription)
        }
        let delegate = ASCMHLChainParser()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.delegate = delegate
        guard parser.parse() else {
            throw TransferError.ascMHLHistoryReadFailed(
                path: url.path,
                reason: parser.parserError?.localizedDescription ?? "Invalid chain XML."
            )
        }
        guard !delegate.entries.isEmpty else {
            throw TransferError.ascMHLHistoryReadFailed(
                path: url.path,
                reason: "The chain contains no generations."
            )
        }
        return delegate.entries.sorted { $0.sequence < $1.sequence }
    }

    static func parseManifest(_ data: Data, at url: URL) throws -> [ASCMHLHistoryFileRecord] {
        let delegate = ASCMHLManifestParser()
        let parser = XMLParser(data: data)
        parser.shouldProcessNamespaces = true
        parser.delegate = delegate
        guard parser.parse() else {
            throw TransferError.ascMHLHistoryReadFailed(
                path: url.path,
                reason: parser.parserError?.localizedDescription ?? "Invalid MHL XML."
            )
        }
        return delegate.records
    }
}

private final class ASCMHLChainParser: NSObject, XMLParserDelegate {
    private(set) var entries: [ASCMHLChainEntry] = []
    private var currentSequence: Int?
    private var currentPath: String?
    private var currentC4: String?
    private var capturedElement: String?
    private var capturedText = ""

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let name = localName(elementName, qName: qName)
        if name == "hashlist" {
            currentSequence = attributeDict["sequencenr"].flatMap { Int($0) }
            currentPath = nil
            currentC4 = nil
        } else if currentSequence != nil, name == "path" || name == "c4" {
            capturedElement = name
            capturedText = ""
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if capturedElement != nil {
            capturedText += string
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let name = localName(elementName, qName: qName)
        if capturedElement == name {
            let value = capturedText.trimmingCharacters(in: .whitespacesAndNewlines)
            if name == "path" {
                currentPath = value
            } else if name == "c4" {
                currentC4 = value
            }
            capturedElement = nil
            capturedText = ""
        } else if name == "hashlist", let sequence = currentSequence,
                  let path = currentPath, let c4 = currentC4 {
            entries.append(ASCMHLChainEntry(sequence: sequence, path: path, c4: c4))
            currentSequence = nil
        }
    }

    private func localName(_ elementName: String, qName: String?) -> String {
        let name = qName ?? elementName
        return name.split(separator: ":").last.map(String.init) ?? name
    }
}

private final class ASCMHLManifestParser: NSObject, XMLParserDelegate {
    private(set) var records: [ASCMHLHistoryFileRecord] = []
    private var isInsideMediaHash = false
    private var currentPath: String?
    private var currentSize: Int64?
    private var currentHashes: [String: String] = [:]
    private var currentActions: [String: String] = [:]
    private var capturedElement: String?
    private var capturedAction: String?
    private var capturedText = ""

    func parser(
        _ parser: XMLParser,
        didStartElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?,
        attributes attributeDict: [String: String] = [:]
    ) {
        let name = localName(elementName, qName: qName)
        if name == "hash" {
            isInsideMediaHash = true
            currentPath = nil
            currentSize = nil
            currentHashes = [:]
            currentActions = [:]
        } else if isInsideMediaHash {
            if name == "path" {
                currentSize = attributeDict["size"].flatMap { Int64($0) }
                capturedElement = name
                capturedText = ""
            } else if let action = attributeDict["action"] {
                capturedElement = name
                capturedText = ""
                capturedAction = action
            }
        }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if capturedElement != nil {
            capturedText += string
        }
    }

    func parser(
        _ parser: XMLParser,
        didEndElement elementName: String,
        namespaceURI: String?,
        qualifiedName qName: String?
    ) {
        let name = localName(elementName, qName: qName)
        if capturedElement == name {
            let value = capturedText.trimmingCharacters(in: .whitespacesAndNewlines)
            if name == "path" {
                currentPath = value
            } else {
                currentHashes[name] = value.lowercased()
                if let capturedAction {
                    currentActions[name] = capturedAction
                }
                capturedAction = nil
            }
            capturedElement = nil
            capturedText = ""
        } else if name == "hash", isInsideMediaHash, let path = currentPath {
            records.append(
                ASCMHLHistoryFileRecord(
                    path: path,
                    size: currentSize,
                    hashes: currentHashes,
                    actions: currentActions
                )
            )
            isInsideMediaHash = false
            currentPath = nil
            currentSize = nil
            currentHashes = [:]
            currentActions = [:]
        }
    }

    private func localName(_ elementName: String, qName: String?) -> String {
        let name = qName ?? elementName
        return name.split(separator: ":").last.map(String.init) ?? name
    }
}
