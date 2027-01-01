import Foundation
import Testing
@testable import Keykode

@Suite
struct FileClassifierTests {
    @Test func recognizesVideoExtensionsCaseInsensitively() {
        for name in ["sample.mov", "sample.MP4", "sample.mxf", "sample.braw", "sample.r3d"] {
            #expect(FileClassifier.isVideo(URL(fileURLWithPath: name)))
        }
    }

    @Test func rejectsNonVideoExtensions() {
        for name in ["metadata.xml", "still.jpg", "proxy.lrf", "notes.txt", "README"] {
            #expect(!FileClassifier.isVideo(URL(fileURLWithPath: name)))
        }
    }

    @Test func recognizesMovieTypesFromUniformTypeIdentifiers() {
        #expect(FileClassifier.isVideo(URL(fileURLWithPath: "sample.mpg")))
    }
}
