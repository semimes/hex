import UIKit

/// Settings › Labs › Adaptive rules: the keyboard works out which rules match where it is now
/// (`AdaptiveContext`) and overlays what they change (`AdaptiveRules.active`), which the
/// settings it reads then return.
@MainActor
extension FullKeyboardView {
    /// The matching rules' changes, for this field, orientation, width and language; true when
    /// they differ from before. The width is the whole keyboard's, Sidekick's column included.
    @discardableResult
    func updateAdaptiveRules() -> Bool {
        let host: UIView = sidekickHost ?? self
        let width = host.bounds.width - host.safeAreaInsets.left - host.safeAreaInsets.right
        let context = AdaptiveContext(field: engine.field, orientation: orientation, safeWidth: width, language: engine.language)
        let next = AdaptiveRuleStore().overrides(in: context)
        guard next != AdaptiveRules.active else { return false }
        AdaptiveRules.active = next
        typingLog?.ui("adaptive_rules", [TypingLogField("changes", .int(next.count))])
        return true
    }

    /// The field or language changed: the settings again, where the rules now change them.
    func applyAdaptiveRules() {
        if updateAdaptiveRules() { syncSettings() }
    }
}
