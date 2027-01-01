import Foundation
import Testing
@testable import Keykode

@Suite
struct AutoSourceDiskMatcherTests {
    @Test func defaultPatternsMatchCameraCardNamesCaseInsensitively() {
        let patterns = AutoSourceDiskMatcher.defaultPatterns
        #expect(patterns == Set([
            "A*_*", "ARRI UDF", "B*_*", "EOS_DIGITAL", "NIKON *",
            "NO NAME", "OsmoAction", "SD_Card", "UNTITLED",
        ]))

        for name in [
            "UNTITLED", "untitled", "ARRI UDF", "arri udf", "A001_C001", "A1_2",
            "B12_34", "EOS_DIGITAL", "NIKON Z 8", "no name", "OsmoAction", "sd_card"
        ] {
            #expect(AutoSourceDiskMatcher.matches(diskName: name, patterns: patterns))
        }
        for name in ["", "UNTITLED 2", "ARRI ALEXA", "C001_C001", "A001", "B12", "NIKON", "SD_Card_2"] {
            #expect(!AutoSourceDiskMatcher.matches(diskName: name, patterns: patterns))
        }
    }

    @Test func semicolonSeparatedPatternsAreTrimmedAndEmptyEntriesIgnored() {
        let patterns = " ; CARD* ; ; second disk ; "

        #expect(AutoSourceDiskMatcher.matches(diskName: "CARD_A", patterns: patterns))
        #expect(AutoSourceDiskMatcher.matches(diskName: "Second Disk", patterns: patterns))
        #expect(!AutoSourceDiskMatcher.matches(diskName: "OTHER", patterns: patterns))
        #expect(AutoSourceDiskMatcher.patterns(from: patterns) == ["CARD*", "second disk"])
    }

    @Test func questionMarkMatchesASingleCharacter() {
        #expect(AutoSourceDiskMatcher.matches(diskName: "A1_CARD", patterns: "A?_*"))
        #expect(!AutoSourceDiskMatcher.matches(diskName: "A12_CARD", patterns: "A?_*"))
    }

    @Test func blankPatternsMatchNothing() {
        #expect(!AutoSourceDiskMatcher.matches(diskName: "ANYTHING", patterns: " ;  "))
    }
}
