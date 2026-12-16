import Foundation
import Testing
@testable import NetypareoKit

@Suite struct ServerTests {
    @Test(arguments: [
        "netypareo.mon-cfa.fr",
        " https://netypareo.mon-cfa.fr ",
        "https://netypareo.mon-cfa.fr/netypareo/",
        "https://NetYPareo.mon-cfa.fr/netypareo/index.php/apprenant/accueil",
    ])
    func readsWhatPeopleCopyFromTheirBrowser(_ input: String) throws {
        let server = try #require(NetypareoServer(input))
        #expect(server.origin == "https://netypareo.mon-cfa.fr")
        #expect(server.basePath == "/netypareo/index.php")
        #expect(server.displayName == "netypareo.mon-cfa.fr")
    }

    @Test func keepsAnotherFolderAndPort() throws {
        let server = try #require(NetypareoServer("http://cfa.example.org:8080/portail/"))
        #expect(server.origin == "http://cfa.example.org:8080")
        #expect(server.basePath == "/portail/index.php")
    }

    @Test(arguments: ["", "   ", "pas une adresse", "ftp://netypareo.mon-cfa.fr"])
    func rejectsInvalidInput(_ input: String) {
        #expect(NetypareoServer(input) == nil)
    }

    @Test func resolvesPortalHostAndAbsolutePaths() throws {
        let server = try #require(NetypareoServer("netypareo.mon-cfa.fr"))
        #expect(server.url("/apprenant/accueil")?.absoluteString
            == "https://netypareo.mon-cfa.fr/netypareo/index.php/apprenant/accueil")
        #expect(server.url("/netypareo/index.php/document/telecharger/abc/")?.absoluteString
            == "https://netypareo.mon-cfa.fr/netypareo/index.php/document/telecharger/abc/")
        #expect(server.url("https://autre.example.org/planning/ical/X/")?.absoluteString
            == "https://autre.example.org/planning/ical/X/")
    }
}
