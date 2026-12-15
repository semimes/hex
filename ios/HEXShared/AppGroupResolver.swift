import Foundation

/// The App Group this build was signed with, which the app, the keyboard and the widgets share
/// (`KeyboardBridge.appGroup`). The App Store and TestFlight sign Hex with `base`
/// (`group.com.semimes.hex`). A sideloading signer can't register that group under your own
/// team, so it registers its own: SideStore and AltStore name it `base` plus `.` and your team
/// ID (other signers, such as Zeus, may name it otherwise), and grant that in the provisioning
/// profile they embed in each bundle, without telling the app. Without this, the app and the
/// keyboard each read their own settings instead of shared ones.
nonisolated enum AppGroupResolver {
    /// `base` where this build may use it, else the group of that name the bundle's provisioning
    /// profile grants and the system lets it open, else `base`.
    static func resolve(base: String, bundle: Bundle = .main, fileManager: FileManager = .default) -> String {
        func usable(_ group: String) -> Bool {
            fileManager.containerURL(forSecurityApplicationGroupIdentifier: group) != nil
        }
        if usable(base) { return base }
        return candidates(base: base, granted: provisionedGroups(in: bundle)).first { usable($0) } ?? base
    }

    /// The granted groups to try: first `base` renamed SideStore's way (`base` followed by a
    /// dot), then any other the profile grants. A profile only grants the groups the signer
    /// registered for Hex's own entitlement, so whatever it named that group is Hex's.
    static func candidates(base: String, granted: [String]) -> [String] {
        let renamed = granted.filter { $0.hasPrefix(base + ".") }
        return renamed + granted.filter { !renamed.contains($0) && $0 != base }
    }

    /// The App Groups the bundle's embedded provisioning profile grants; none in an App Store build,
    /// which has no profile in it.
    static func provisionedGroups(in bundle: Bundle) -> [String] {
        guard let url = bundle.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: url) else { return [] }
        return groups(inProfile: data)
    }

    /// The `com.apple.security.application-groups` entitlement of a provisioning profile: a
    /// signed (CMS) envelope around a property list, read without checking the signature (the
    /// system already did, and only grants what it says).
    static func groups(inProfile data: Data) -> [String] {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex),
              let plist = try? PropertyListSerialization.propertyList(
                  from: data.subdata(in: start.lowerBound..<end.upperBound), format: nil
              ) as? [String: Any],
              let entitlements = plist["Entitlements"] as? [String: Any]
        else { return [] }
        return entitlements["com.apple.security.application-groups"] as? [String] ?? []
    }
}
