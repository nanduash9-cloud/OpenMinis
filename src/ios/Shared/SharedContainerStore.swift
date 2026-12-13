import Foundation

/// Reads and writes PendingShare data to the App Group shared container.
/// Compiled into both the main app target and the Share Extension target.
enum SharedContainerStore {
    static let appGroupID = "group.com.openminis.app"

    private static let pendingShareKey = "pendingShare"

    private static func transferDefaults(allowPrivateFallback: Bool) -> UserDefaults? {
        if sharedFileDirectory != nil { return UserDefaults(suiteName: appGroupID) }
        return allowPrivateFallback ? .standard : nil
    }

    // Only the main application opts into private transfer storage. The Share
    // Extension must report missing App Group access rather than staging
    // attachments the main application can never read.
    static var appTransferDirectory: URL? {
        sharedFileDirectory ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)
            .first?.appendingPathComponent("MinisLocalTransfers", isDirectory: true)
    }

    private static func pendingKey(allowPrivateFallback: Bool) -> String {
        if allowPrivateFallback && sharedFileDirectory == nil { return "minis.localPendingShare" }
        return pendingShareKey
    }

    /// Directory in the shared container for transferring attachment files.
    static var sharedFileDirectory: URL? {
        // Also compiled by the iOS Share Extension, which has no AppDirectories.
        #if os(macOS)
        AppDirectories.appGroupContainer(appGroupID)?
            .appendingPathComponent("ShareExtension", isDirectory: true)
        #else
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: appGroupID)?
            .appendingPathComponent("ShareExtension", isDirectory: true)
        #endif
    }

    // MARK: - Write (called by Share Extension)

    static func savePendingShare(_ share: PendingShare, allowPrivateFallback: Bool = false) {
        guard let defaults = transferDefaults(allowPrivateFallback: allowPrivateFallback) else { return }
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(share) {
            defaults.set(data, forKey: pendingKey(allowPrivateFallback: allowPrivateFallback))
            defaults.synchronize()
        }
    }

    // MARK: - Read & Consume (called by main app)

    static func loadPendingShare(allowPrivateFallback: Bool = false) -> PendingShare? {
        guard let defaults = transferDefaults(allowPrivateFallback: allowPrivateFallback),
              let data = defaults.data(forKey: pendingKey(allowPrivateFallback: allowPrivateFallback)) else { return nil }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(PendingShare.self, from: data)
    }

    static func clearPendingShare(allowPrivateFallback: Bool = false) {
        transferDefaults(allowPrivateFallback: allowPrivateFallback)?.removeObject(forKey: pendingKey(allowPrivateFallback: allowPrivateFallback))
        transferDefaults(allowPrivateFallback: allowPrivateFallback)?.synchronize()
    }

    /// Remove all files from the shared transfer directory.
    static func cleanSharedFiles(allowPrivateFallback: Bool = false) {
        guard let dir = (allowPrivateFallback ? appTransferDirectory : sharedFileDirectory) else { return }
        let fm = FileManager.default
        if let files = try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil) {
            for file in files {
                try? fm.removeItem(at: file)
            }
        }
    }
}
