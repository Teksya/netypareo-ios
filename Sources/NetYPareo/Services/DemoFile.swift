import UIKit

/// Pièce jointe du mode démo : un PDF d'une page fabriqué sur place, pour montrer l'ouverture avec Quick Look.
enum DemoFile {
    static func make(name: String) throws -> URL {
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        let page = CGRect(x: 0, y: 0, width: 595, height: 842)
        try UIGraphicsPDFRenderer(bounds: page).writePDF(to: url) { context in
            context.beginPage()
            let title = (name as NSString).deletingPathExtension
            title.draw(at: CGPoint(x: 60, y: 80), withAttributes: [.font: UIFont.boldSystemFont(ofSize: 24)])
            "Document fictif du mode démo de NetYParéo+.".draw(
                at: CGPoint(x: 60, y: 130), withAttributes: [.font: UIFont.systemFont(ofSize: 14), .foregroundColor: UIColor.darkGray])
        }
        return url
    }
}
