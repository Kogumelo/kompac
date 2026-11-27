import Foundation
import Testing
@testable import KompacCore

@Test func finderRequestRoundTrip() throws {
    // characters that break a query string or a URL: & = + # % ? space, accents, emoji
    let items = ["/Users/a/Relatórios & Notas", "/tmp/a+b=c#d%e?f.txt", "/Volumes/Disco Externo/foto 🍄.jpg"]
        .map { URL(fileURLWithPath: $0) }
    for action in [FinderRequest.Action.zip, .window, .extractHere, .open] {
        let request = FinderRequest(action: action, items: items)
        #expect(request.url.scheme == "kompac")
        let back = try #require(FinderRequest(url: URL(string: request.url.absoluteString)!))
        #expect(back == request)
    }
}

@Test func finderRequestRejectsMalformed() {
    let bad = [
        "kompac://compress?action=zip",                          // no items
        "kompac://compress?path=/tmp/x",                         // no action
        "kompac://compress?action=delete&path=/tmp/x",           // unknown action
        "kompac://compress?action=zip&path=tmp/x",               // relative path
        "kompac://extract?action=zip&path=/tmp/x",               // host of the other kind of action
        "kompac://compress?action=open&path=/tmp/x",             // host of the other kind of action
        "kompac://delete?action=zip&path=/tmp/x",                // unknown host
        "kompac://compress?action=zip&path=/tmp/x&password=1",   // unknown key
        "http://compress?action=zip&path=/tmp/x",                // another scheme
    ]
    for text in bad {
        #expect(FinderRequest(url: URL(string: text)!) == nil, "\(text)")
    }
}

@Test func finderRequestStandardizesPaths() throws {
    let r = try #require(FinderRequest(url: URL(string: "kompac://compress?action=window&path=/tmp/a/../b")!))
    #expect(r.items.map(\.path) == ["/tmp/b"])
}

@Test func finderRequestHosts() {
    let item = [URL(fileURLWithPath: "/tmp/x.zip")]
    #expect(FinderRequest(action: .zip, items: item).url.host == "compress")
    #expect(FinderRequest(action: .extractHere, items: item).url.host == "extract")
}

@Test func finderRequestRecognizesArchives() {
    for name in ["/tmp/FIDE1700.rar", "/tmp/a.ZIP", "/tmp/b.tar.gz", "/tmp/c.tgz", "/tmp/d.7z.001", "/tmp/e.zst", "/tmp/f.dmg"] {
        #expect(FinderRequest.isArchive(URL(fileURLWithPath: name)), "\(name)")
    }
    for name in ["/tmp/index.php", "/tmp/sem-extensao", "/tmp/logo.jpg"] {
        #expect(!FinderRequest.isArchive(URL(fileURLWithPath: name)), "\(name)")
    }
    // a folder named like an archive is not one
    #expect(!FinderRequest.isArchive(URL(fileURLWithPath: "/tmp/pasta.zip", isDirectory: true)))
}

/// Every archive the Finder menu offers to extract also lists Kompac in Open With: its extension belongs to one of
/// the app's document types, through a type declared by the app or by macOS itself. Apple's declarations are read
/// from the system bundles, because the type database on this Mac also holds the installed Kompac's, which would
/// hide a gap. Regression: .rar was claimed as com.rarlab.rar-archive, which macOS knows with no extension.
@Test func everyArchiveTheFinderMenuExtractsOpensInKompac() throws {
    let root = URL(fileURLWithPath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
        .deletingLastPathComponent()
    let app = try plist(root.appendingPathComponent("Info.plist"))
    let system = try ["/System/Library/CoreServices/CoreTypes.bundle/Contents/Info.plist",
                      "/System/Library/CoreServices/DiskImageMounter.app/Contents/Info.plist"]
        .map { try plist(URL(fileURLWithPath: $0)) }
    var extensions: [String: Set<String>] = [:]  // type identifier → its extensions
    for declarations in [app] + system {
        for key in ["UTExportedTypeDeclarations", "UTImportedTypeDeclarations"] {
            for t in declarations[key] as? [[String: Any]] ?? [] {
                guard let id = t["UTTypeIdentifier"] as? String else { continue }
                let tag = (t["UTTypeTagSpecification"] as? [String: Any])?["public.filename-extension"]
                let exts = tag as? [String] ?? (tag as? String).map { [$0] } ?? []
                extensions[id, default: []].formUnion(exts.map { $0.lowercased() })
            }
        }
    }
    let claimed = (app["CFBundleDocumentTypes"] as? [[String: Any]] ?? []).flatMap { $0["LSItemContentTypes"] as? [String] ?? [] }
    // "001" (first part of a split archive) has no type of its own: only the Finder menu opens it.
    for ext in FinderRequest.archiveExtensions.subtracting(["001"]).sorted() {
        #expect(claimed.contains { extensions[$0]?.contains(ext) == true }, "no document type opens .\(ext)")
    }
}

private func plist(_ url: URL) throws -> [String: Any] {
    try PropertyListSerialization.propertyList(from: Data(contentsOf: url), format: nil) as? [String: Any] ?? [:]
}
