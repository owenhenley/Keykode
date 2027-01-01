import Testing
@testable import Keykode

@Suite
struct CollapsedNameResolverTests {
    @Test func collapsedNamesKeepUnambiguousFilenamesInInputOrder() throws {
        #expect(
            try CollapsedNameResolver.collapsedNames(for: ["CLIP/ONE.MP4", "PROXY/TWO.MP4"]) ==
                ["ONE.MP4", "TWO.MP4"]
        )
    }

    @Test func collapsedNamesPrefixTwoWayClashesWithParentFolders() throws {
        #expect(
            try CollapsedNameResolver.collapsedNames(for: ["CLIP/C0001.MP4", "PROXY/C0001.MP4"]) ==
                ["CLIP_C0001.MP4", "PROXY_C0001.MP4"]
        )
    }

    @Test func collapsedNamesUseTwoParentLevelsWhenOneLevelStillClashes() throws {
        #expect(
            try CollapsedNameResolver.collapsedNames(for: [
                "A/CLIP/C0001.MP4",
                "B/CLIP/C0001.MP4"
            ]) == [
                "A_CLIP_C0001.MP4",
                "B_CLIP_C0001.MP4"
            ]
        )
    }

    @Test func collapsedNamesDetectCaseInsensitiveClashes() throws {
        #expect(
            try CollapsedNameResolver.collapsedNames(for: [
                "CLIP/C0001.MP4",
                "proxy/c0001.mp4"
            ]) == [
                "CLIP_C0001.MP4",
                "proxy_c0001.mp4"
            ]
        )
    }

    @Test func rootFilenameStaysPlainBesideNestedClash() throws {
        #expect(
            try CollapsedNameResolver.collapsedNames(for: [
                "C0001.MP4",
                "CLIP/C0001.MP4"
            ]) == [
                "C0001.MP4",
                "CLIP_C0001.MP4"
            ]
        )
    }

    @Test func generatedNameCollisionAdvancesTheGeneratedName() throws {
        #expect(
            try CollapsedNameResolver.collapsedNames(for: [
                "A/CLIP/C0001.MP4",
                "B/PROXY/C0001.MP4",
                "CLIP_C0001.MP4"
            ]) == [
                "A_CLIP_C0001.MP4",
                "PROXY_C0001.MP4",
                "CLIP_C0001.MP4"
            ]
        )
    }

    @Test func generatedNamesAcrossDifferentBasenamesAdvancePastEachOther() throws {
        #expect(
            try CollapsedNameResolver.collapsedNames(for: [
                "A_x/y.mov",
                "B/y.mov",
                "root/A/x_y.mov",
                "foo/x_y.mov"
            ]) == [
                "A_x_y.mov",
                "B_y.mov",
                "root_A_x_y.mov",
                "foo_x_y.mov"
            ]
        )
    }

    @Test func exhaustedCaseInsensitivePrefixesReportOriginalPaths() {
        // Both parent components are exhausted and differ only by case, so no unique flattened names can be formed.
        do {
            _ = try CollapsedNameResolver.collapsedNames(for: ["X/C1.MP4", "x/c1.mp4"])
            Issue.record("Expected an irreconcilable collapsed-name conflict.")
        } catch let TransferError.collapseNameConflict(paths) {
            #expect(paths == ["X/C1.MP4", "x/c1.mp4"])
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }

    @Test func exhaustedGeneratedNameCollidingWithAnOriginalNameReportsConflict() {
        do {
            _ = try CollapsedNameResolver.collapsedNames(for: [
                "CLIP/C1.MP4",
                "PROXY/C1.MP4",
                "CLIP_C1.MP4"
            ])
            Issue.record("Expected the generated name to conflict with the existing root filename.")
        } catch let TransferError.collapseNameConflict(paths) {
            #expect(paths == ["CLIP/C1.MP4", "CLIP_C1.MP4"])
        } catch {
            Issue.record("Unexpected error: \(error)")
        }
    }
}
