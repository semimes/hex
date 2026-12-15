import SafariServices
import UIKit

/// Hex's web pages for the iPhone app.
enum HexLinks {
    static let site = URL(string: "https://github.com/semimes/hex")!
    static let privacyPolicy = URL(string: "https://github.com/semimes/hex/blob/dev/ios/PRIVACY.md")!
    static let support = URL(string: "https://github.com/semimes/hex/issues")!
    static let appStoreReview = URL(string: "itms-apps://itunes.apple.com/app/id6846103866?action=write-review")!
}

/// Opens a web page in Safari inside Hex (`SFSafariViewController`), over whatever is showing.
@MainActor
enum SafariSheet {
    static func present(_ url: URL) {
        let scene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first { $0.activationState == .foregroundActive }
        guard var top = scene?.keyWindow?.rootViewController else { return }
        while let presented = top.presentedViewController, !presented.isBeingDismissed {
            top = presented
        }
        let controller = SFSafariViewController(url: url)
        controller.overrideUserInterfaceStyle = .dark
        top.present(controller, animated: true)
    }
}
