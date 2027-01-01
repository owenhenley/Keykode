import Testing
@testable import Keykode

@Suite
struct UniqueSourceFolderNamerTests {
    @Test func duplicateSourceNamesGetFinderStyleSuffixes() {
        #expect(
            UniqueSourceFolderNamer.uniqueNames(for: ["CARD", "CARD", "OTHER", "card", "CARD 2"]) ==
                ["CARD", "CARD 2", "OTHER", "card 3", "CARD 2 2"]
        )
    }
}
