import Foundation
import KeykodeTestResources
import Testing
@testable import Keykode

@Suite
@MainActor
struct ASCMHLIntegrationTests {
    @Test func transferCreatesValidGenerationAndCarriesHistoryAsVerified() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("golden", isDirectory: true)
        let firstDestination = temporaryDirectory.url.appendingPathComponent("first-destination", isDirectory: true)
        let secondDestination = temporaryDirectory.url.appendingPathComponent("second-destination", isDirectory: true)
        let fileData = try createReferenceTree(at: source)
        try FileManager.default.createDirectory(at: firstDestination, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: secondDestination, withIntermediateDirectories: true)

        let firstContext = TransferViewModelTestContext(createASCMHL: true)
        defer { firstContext.cleanUp() }
        firstContext.viewModel.sourceDrive = try requireDriveInfo(at: source)
        firstContext.viewModel.addDestinations([try requireDriveInfo(at: firstDestination)])
        await firstContext.viewModel.runTransfer()

        #expect(!firstContext.viewModel.showError)
        #expect(firstContext.viewModel.settings.verificationMode == .sourceAndDestination)
        let firstSealedFolder = firstDestination.appendingPathComponent("golden", isDirectory: true)
        let optionalFirstHistory = try ASCMHLHistory.read(from: firstSealedFolder)
        let firstHistory = try #require(optionalFirstHistory)
        #expect(firstHistory.generations.count == 1)
        let firstGeneration = try #require(firstHistory.generations.first)
        #expect(firstGeneration.chainEntry.sequence == 1)
        #expect(firstGeneration.chainEntry.path.hasPrefix("0001_golden_"))
        #expect(Set(firstGeneration.records.map(\.path)) == Set(fileData.keys))
        #expect(firstGeneration.records.count == fileData.count)
        for record in firstGeneration.records {
            let data = try #require(fileData[record.path])
            #expect(record.size == Int64(data.count))
            #expect(record.hashes["xxh64"] == String(format: "%016llx", XXHash64.hash(data)))
            #expect(record.actions["xxh64"] == "original")
        }

        let firstManifestURL = firstSealedFolder.appendingPathComponent("ascmhl")
            .appendingPathComponent(firstGeneration.chainEntry.path)
        let firstManifest = try String(contentsOf: firstManifestURL, encoding: .utf8)
        #expect(firstManifest.contains("<tool version=\"\(AppInfo.version)\">Keykode</tool>"))
        #expect(firstManifest.contains("<process>transfer</process>"))
        #expect(firstManifest.contains("<pattern>.DS_Store</pattern>"))
        #expect(firstManifest.contains("<pattern>ascmhl</pattern>"))
        #expect(firstManifest.contains("<pattern>ascmhl/</pattern>"))
        #expect(firstManifest.contains(">0b0c3682058aa552</xxh64>"))
        #expect(firstManifest.contains(">0480951228790ae0</xxh64>"))
        #expect(firstManifest.contains(">ef46db3751d8e999</xxh64>"))
        #expect(firstManifest.contains(">116746aabb700f6c</xxh64>"))
        #expect(firstManifest.contains(">ae3977fbdd8bfa2c</xxh64>"))
        #expect(firstManifest.contains(">eeb37bdaca902ed0</xxh64>"))
        #expect(firstManifest.contains(">3d4524c70bd9b7be</xxh64>"))
        let firstManifestValidation = try validateASCMHLXML(at: firstManifestURL, schemaName: "ASCMHL")
        #expect(firstManifestValidation.status == 0)
        if firstManifestValidation.status != 0 {
            print(firstManifestValidation.output)
        }
        let firstChainURL = firstSealedFolder.appendingPathComponent("ascmhl/ascmhl_chain.xml")
        let firstChainValidation = try validateASCMHLXML(at: firstChainURL, schemaName: "ASCMHLDirectory__combined")
        #expect(firstChainValidation.status == 0)
        if firstChainValidation.status != 0 {
            print(firstChainValidation.output)
        }

        let firstLogURL = try #require(checksumLogs(in: firstDestination).first)
        let firstLog = try String(contentsOf: firstLogURL, encoding: .utf8)
        #expect(firstLog.contains("ASC MHL:       golden/ascmhl/\(firstGeneration.chainEntry.path)"))
        #expect(!firstLog.contains("== ASC MHL History Copied =="))

        let secondContext = TransferViewModelTestContext(createASCMHL: true)
        defer { secondContext.cleanUp() }
        secondContext.viewModel.sourceDrive = try requireDriveInfo(at: firstSealedFolder)
        secondContext.viewModel.addDestinations([try requireDriveInfo(at: secondDestination)])
        await secondContext.viewModel.runTransfer()

        #expect(!secondContext.viewModel.showError)
        let secondSealedFolder = secondDestination.appendingPathComponent("golden", isDirectory: true)
        let optionalSecondHistory = try ASCMHLHistory.read(from: secondSealedFolder)
        let secondHistory = try #require(optionalSecondHistory)
        #expect(secondHistory.generations.count == 2)
        let secondGeneration = try #require(secondHistory.generations.last)
        #expect(secondGeneration.chainEntry.sequence == 2)
        #expect(secondGeneration.chainEntry.path.hasPrefix("0002_golden_"))
        #expect(secondGeneration.records.count == fileData.count)
        #expect(secondGeneration.records.allSatisfy { $0.actions["xxh64"] == "verified" })

        for (path, data) in fileData {
            #expect(try Data(contentsOf: secondSealedFolder.appendingPathComponent(path)) == data)
        }
        for generation in secondHistory.generations {
            let manifestURL = secondSealedFolder.appendingPathComponent("ascmhl")
                .appendingPathComponent(generation.chainEntry.path)
            #expect(try validateASCMHLXML(at: manifestURL, schemaName: "ASCMHL").status == 0)
        }
        let secondChainURL = secondSealedFolder.appendingPathComponent("ascmhl/ascmhl_chain.xml")
        #expect(try validateASCMHLXML(at: secondChainURL, schemaName: "ASCMHLDirectory__combined").status == 0)

        let secondLogURL = try #require(checksumLogs(in: secondDestination).first)
        let secondLog = try String(contentsOf: secondLogURL, encoding: .utf8)
        #expect(linesInLogSection("ASC MHL History Copied", log: secondLog) == [
            "ascmhl/\(firstGeneration.chainEntry.path)",
            "ascmhl/ascmhl_chain.xml",
        ])
        #expect(secondContext.viewModel.transferProgress[0]?.transferBytes == fileData.values.reduce(Int64(0)) {
            $0 + Int64($1.count)
        })
        #expect(secondContext.viewModel.transferProgress[0]?.verificationBytes == fileData.values.reduce(Int64(0)) {
            $0 + Int64($1.count)
        })
    }

    @Test func tamperedHistoryFailsBeforeAppendingGeneration() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let originalSource = temporaryDirectory.url.appendingPathComponent("CARD", isDirectory: true)
        try createFile(Data("clip contents".utf8), at: originalSource.appendingPathComponent("clip.mov"))
        let baselineDestination = temporaryDirectory.url.appendingPathComponent("baseline", isDirectory: true)
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        try FileManager.default.createDirectory(at: baselineDestination, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let baselineContext = TransferViewModelTestContext(createASCMHL: true)
        defer { baselineContext.cleanUp() }
        baselineContext.viewModel.sourceDrive = try requireDriveInfo(at: originalSource)
        baselineContext.viewModel.addDestinations([try requireDriveInfo(at: baselineDestination)])
        await baselineContext.viewModel.runTransfer()
        #expect(!baselineContext.viewModel.showError)

        let sealedSource = baselineDestination.appendingPathComponent("CARD", isDirectory: true)
        let tamperedSource = temporaryDirectory.url.appendingPathComponent("tampered-card", isDirectory: true)
        try FileManager.default.copyItem(at: sealedSource, to: tamperedSource)
        let optionalOriginalHistory = try ASCMHLHistory.read(from: tamperedSource)
        let originalHistory = try #require(optionalOriginalHistory)
        let originalHash = try #require(originalHistory.generations.first?.records.first?.hashes["xxh64"])
        let tamperedHash = originalHash == "0000000000000000" ? "1111111111111111" : "0000000000000000"
        let manifestURL = tamperedSource.appendingPathComponent("ascmhl")
            .appendingPathComponent(try #require(originalHistory.generations.first?.chainEntry.path))
        let manifestText = try String(contentsOf: manifestURL, encoding: .utf8)
        try manifestText.replacingOccurrences(of: originalHash, with: tamperedHash)
            .write(to: manifestURL, atomically: true, encoding: .utf8)

        let context = TransferViewModelTestContext(createASCMHL: true)
        defer { context.cleanUp() }
        context.viewModel.sourceDrive = try requireDriveInfo(at: tamperedSource)
        context.viewModel.addDestinations([try requireDriveInfo(at: destination)])
        await context.viewModel.runTransfer()

        let expectedHash = String(format: "%016llx", XXHash64.hash(Data("clip contents".utf8)))
        let expectedError = "ASC MHL history mismatch for clip.mov: recorded \(tamperedHash), found \(expectedHash)"
        #expect(context.viewModel.showError)
        #expect(context.viewModel.errorMessage == expectedError)
        #expect(context.viewModel.transferProgress[0]?.state == .failed)

        let destinationFolder = destination.appendingPathComponent("tampered-card", isDirectory: true)
        let optionalCopiedHistory = try ASCMHLHistory.read(from: destinationFolder)
        let copiedHistory = try #require(optionalCopiedHistory)
        #expect(copiedHistory.generations.count == 1)
        #expect(
            try FileManager.default.contentsOfDirectory(
                at: destinationFolder.appendingPathComponent("ascmhl"),
                includingPropertiesForKeys: nil
            ).filter { $0.pathExtension == "mhl" }.count == 1
        )
        let failureLogURL = try #require(checksumLogs(in: destination).first)
        #expect(failureLogURL.lastPathComponent.hasSuffix("_failure.log"))
        let failureLog = try String(contentsOf: failureLogURL, encoding: .utf8)
        #expect(failureLog.contains(expectedError))
    }

    @Test func failedDestinationDoesNotReceiveANewGeneration() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("source", isDirectory: true)
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        try createFile(Data("clip".utf8), at: source.appendingPathComponent("clip.mov"))
        try FileManager.default.createDirectory(
            at: destination.appendingPathComponent("source/clip.mov", isDirectory: true),
            withIntermediateDirectories: true
        )

        let context = TransferViewModelTestContext(createASCMHL: true)
        defer { context.cleanUp() }
        context.viewModel.sourceDrive = try requireDriveInfo(at: source)
        context.viewModel.addDestinations([try requireDriveInfo(at: destination)])
        await context.viewModel.runTransfer()

        #expect(context.viewModel.showError)
        #expect(!FileManager.default.fileExists(
            atPath: destination.appendingPathComponent("source/ascmhl").path
        ))
        let logURL = try #require(checksumLogs(in: destination).first)
        #expect(logURL.lastPathComponent.hasSuffix("_failure.log"))
    }

    @Test func historyMismatchFailsOnlyTheConflictingDestination() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let previousSource = temporaryDirectory.url.appendingPathComponent("previous/CARD", isDirectory: true)
        let previousDestination = temporaryDirectory.url.appendingPathComponent("destination-two", isDirectory: true)
        try createFile(Data("previous contents".utf8), at: previousSource.appendingPathComponent("clip.mov"))
        try FileManager.default.createDirectory(at: previousDestination, withIntermediateDirectories: true)

        let previousContext = TransferViewModelTestContext(createASCMHL: true)
        previousContext.viewModel.sourceDrive = try requireDriveInfo(at: previousSource)
        previousContext.viewModel.addDestinations([try requireDriveInfo(at: previousDestination)])
        await previousContext.viewModel.runTransfer()
        #expect(!previousContext.viewModel.showError)
        previousContext.cleanUp()

        let source = temporaryDirectory.url.appendingPathComponent("current/CARD", isDirectory: true)
        let firstDestination = temporaryDirectory.url.appendingPathComponent("destination-one", isDirectory: true)
        try createFile(Data("current contents".utf8), at: source.appendingPathComponent("clip.mov"))
        try FileManager.default.createDirectory(at: firstDestination, withIntermediateDirectories: true)

        let context = TransferViewModelTestContext(createASCMHL: true)
        defer { context.cleanUp() }
        context.viewModel.sourceDrive = try requireDriveInfo(at: source)
        context.viewModel.addDestinations([
            try requireDriveInfo(at: firstDestination),
            try requireDriveInfo(at: previousDestination),
        ])
        await context.viewModel.runTransfer()

        #expect(context.viewModel.showError)
        #expect(context.viewModel.transferProgress[0]?.state == .completed)
        #expect(context.viewModel.transferProgress[1]?.state == .failed)
        let successfulFolder = firstDestination.appendingPathComponent("CARD", isDirectory: true)
        let failedFolder = previousDestination.appendingPathComponent("CARD", isDirectory: true)
        #expect(try ASCMHLHistory.read(from: successfulFolder)?.generations.count == 1)
        #expect(try ASCMHLHistory.read(from: failedFolder)?.generations.count == 1)
        let failedLog = try #require(
            checksumLogs(in: previousDestination).first { $0.lastPathComponent.hasSuffix("_failure.log") }
        )
        let failureContents = try String(contentsOf: failedLog, encoding: .utf8)
        #expect(failureContents.contains("ASC MHL history mismatch for clip.mov: recorded"))
        let successfulLog = try #require(
            checksumLogs(in: firstDestination).first { $0.lastPathComponent.hasSuffix(".log") }
        )
        #expect(!successfulLog.lastPathComponent.hasSuffix("_failure.log"))
    }

    @Test func historyWithOnlyMD5IsCarriedAsOriginalAndExplainedInLog() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("CARD", isDirectory: true)
        let data = Data("legacy medium".utf8)
        try createFile(data, at: source.appendingPathComponent("clip.mov"))
        let historyFolder = source.appendingPathComponent("ascmhl", isDirectory: true)
        try FileManager.default.createDirectory(at: historyFolder, withIntermediateDirectories: true)

        for (resourceName, fileExtension) in [
            ("0001_CARD_2020-01-02_030405Z", "mhl"),
            ("ascmhl_chain", "xml"),
        ] {
            let resource = try #require(
                KeykodeTestResources.bundle.url(
                    forResource: resourceName,
                    withExtension: fileExtension,
                    subdirectory: "ascmhl/md5-history"
                )
            )
            try FileManager.default.copyItem(
                at: resource,
                to: historyFolder.appendingPathComponent("\(resourceName).\(fileExtension)")
            )
        }

        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)
        let context = TransferViewModelTestContext(createASCMHL: true)
        defer { context.cleanUp() }
        context.viewModel.sourceDrive = try requireDriveInfo(at: source)
        context.viewModel.addDestinations([try requireDriveInfo(at: destination)])
        await context.viewModel.runTransfer()

        #expect(!context.viewModel.showError)
        let sealedFolder = destination.appendingPathComponent("CARD", isDirectory: true)
        let optionalHistory = try ASCMHLHistory.read(from: sealedFolder)
        let history = try #require(optionalHistory)
        #expect(history.generations.count == 2)
        let newGeneration = try #require(history.generations.last)
        #expect(newGeneration.records.first?.actions["xxh64"] == "original")
        try expectValidASCMHLHistory(at: sealedFolder)
        let logURL = try #require(checksumLogs(in: destination).first)
        let log = try String(contentsOf: logURL, encoding: .utf8)
        #expect(
            log.contains(
                "ASC MHL note: ASC MHL history contains no XXH64 records for prior files; those files are marked original."
            )
        )
    }

    @Test func singleFileSourceDoesNotCreateMHL() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("clip.mov")
        let destination = temporaryDirectory.url.appendingPathComponent("destination", isDirectory: true)
        try Data("single clip".utf8).write(to: source)
        try FileManager.default.createDirectory(at: destination, withIntermediateDirectories: true)

        let context = TransferViewModelTestContext(createASCMHL: true)
        defer { context.cleanUp() }
        context.viewModel.sourceDrive = try requireDriveInfo(at: source)
        context.viewModel.addDestinations([try requireDriveInfo(at: destination)])
        await context.viewModel.runTransfer()

        #expect(!context.viewModel.showError)
        #expect(try Data(contentsOf: destination.appendingPathComponent("clip.mov")) == Data("single clip".utf8))
        #expect(!FileManager.default.fileExists(atPath: destination.appendingPathComponent("ascmhl").path))
        let logURL = try #require(checksumLogs(in: destination).first)
        let log = try String(contentsOf: logURL, encoding: .utf8)
        #expect(log.contains("ASC MHL:       not created (single-file source)"))
    }

    @Test func collapsedMHLDoesNotCarrySourceHistory() async throws {
        let temporaryDirectory = try TemporaryDirectory()
        defer { temporaryDirectory.remove() }

        let source = temporaryDirectory.url.appendingPathComponent("CARD", isDirectory: true)
        try createFile(Data("first".utf8), at: source.appendingPathComponent("PRIVATE/first.mov"))
        try createFile(Data("second".utf8), at: source.appendingPathComponent("DCIM/second.mp4"))
        let baselineDestination = temporaryDirectory.url.appendingPathComponent("baseline", isDirectory: true)
        let collapsedDestination = temporaryDirectory.url.appendingPathComponent("collapsed", isDirectory: true)
        try FileManager.default.createDirectory(at: baselineDestination, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: collapsedDestination, withIntermediateDirectories: true)

        let baselineContext = TransferViewModelTestContext(createASCMHL: true)
        defer { baselineContext.cleanUp() }
        baselineContext.viewModel.sourceDrive = try requireDriveInfo(at: source)
        baselineContext.viewModel.addDestinations([try requireDriveInfo(at: baselineDestination)])
        await baselineContext.viewModel.runTransfer()
        #expect(!baselineContext.viewModel.showError)

        let sealedSource = baselineDestination.appendingPathComponent("CARD", isDirectory: true)
        let context = TransferViewModelTestContext(
            collapseFolderStructure: true,
            createASCMHL: true
        )
        defer { context.cleanUp() }
        context.viewModel.sourceDrive = try requireDriveInfo(at: sealedSource)
        context.viewModel.addDestinations([try requireDriveInfo(at: collapsedDestination)])
        await context.viewModel.runTransfer()

        #expect(!context.viewModel.showError)
        let collapsedRoot = collapsedDestination.appendingPathComponent("CARD", isDirectory: true)
        let optionalHistory = try ASCMHLHistory.read(from: collapsedRoot)
        let history = try #require(optionalHistory)
        #expect(history.generations.count == 1)
        #expect(Set(history.generations[0].records.map(\.path)) == Set(["first.mov", "second.mp4"]))
        #expect(history.generations[0].records.allSatisfy { $0.actions["xxh64"] == "original" })
        try expectValidASCMHLHistory(at: collapsedRoot)
        let logURL = try #require(checksumLogs(in: collapsedDestination).first)
        let log = try String(contentsOf: logURL, encoding: .utf8)
        #expect(log.contains("ASC MHL note: ASC MHL history not carried (collapsed layout)"))
        #expect(!log.contains("== ASC MHL History Copied =="))
    }
}

@MainActor
private func createReferenceTree(at folder: URL) throws -> [String: Data] {
    let fileData = [
        "alpha.txt": Data("alpha\n".utf8),
        "nested/beta.bin": Data([0, 1, 2, 255]),
        "nested/deep/gamma.txt": Data("gamma payload\n".utf8),
    ]
    for (path, data) in fileData {
        try createFile(data, at: folder.appendingPathComponent(path))
    }
    try FileManager.default.createDirectory(
        at: folder.appendingPathComponent("empty", isDirectory: true),
        withIntermediateDirectories: true
    )
    let modificationDate = Date(timeIntervalSince1970: 1_609_459_200)
    for path in fileData.keys {
        try FileManager.default.setAttributes(
            [.modificationDate: modificationDate],
            ofItemAtPath: folder.appendingPathComponent(path).path
        )
    }
    for path in ["empty", "nested", "nested/deep"] {
        try FileManager.default.setAttributes(
            [.modificationDate: modificationDate],
            ofItemAtPath: folder.appendingPathComponent(path).path
        )
    }
    return fileData
}

private func expectValidASCMHLHistory(at folder: URL) throws {
    let optionalHistory = try ASCMHLHistory.read(from: folder)
    let history = try #require(optionalHistory)
    let historyDirectory = folder.appendingPathComponent("ascmhl", isDirectory: true)
    for generation in history.generations {
        let manifest = historyDirectory.appendingPathComponent(generation.chainEntry.path)
        let validation = try validateASCMHLXML(at: manifest, schemaName: "ASCMHL")
        #expect(validation.status == 0)
        if validation.status != 0 {
            print(validation.output)
        }
    }
    let chain = historyDirectory.appendingPathComponent("ascmhl_chain.xml")
    let validation = try validateASCMHLXML(at: chain, schemaName: "ASCMHLDirectory__combined")
    #expect(validation.status == 0)
    if validation.status != 0 {
        print(validation.output)
    }
}
