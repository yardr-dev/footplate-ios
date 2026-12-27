import SwiftUI
import UIKit

// The system's share sheet on a file the app wrote itself: a deck's PDF
// (`Deck.savePDF`) and an opened picture (`sharePicture`).

/// Opens the sheet on `file`, over whatever is shown in `view`'s window, as a
/// popover over the middle of `view` on an iPad. The directory `file` stands
/// in goes when the sheet closes, and a launch empties the saves folder of one
/// that did not (`sweepSaves`).
@MainActor
func presentShareSheet(on file: URL, over view: UIView) {
    guard var top = view.window?.rootViewController else { return }
    while let presented = top.presentedViewController { top = presented }
    let sheet = UIActivityViewController(activityItems: [file], applicationActivities: nil)
    sheet.completionWithItemsHandler = { _, _, _, _ in
        try? FileManager.default.removeItem(at: file.deletingLastPathComponent())
    }
    sheet.popoverPresentationController?.sourceView = view
    sheet.popoverPresentationController?.sourceRect = CGRect(x: view.bounds.midX, y: view.bounds.midY, width: 0, height: 0)
    sheet.popoverPresentationController?.permittedArrowDirections = []
    top.present(sheet, animated: true)
}

/// Where the sheet is opened over: an empty view of the screen it is put on.
final class ShareAnchor {
    fileprivate(set) weak var view: UIView?
}

/// Puts `anchor`'s view in the screen's hierarchy, taking no touch.
struct ShareAnchorView: UIViewRepresentable {
    var anchor: ShareAnchor

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        anchor.view = view
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {}
}
