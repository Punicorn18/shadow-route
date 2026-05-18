import Foundation

/// On-disk cache for the raw JSON payloads returned by `CoolMapService`.
///
/// We persist the response bodies (not decoded `MapMarker`s) so the cache is
/// independent of any model evolution — a Swift refactor to `MapMarker` won't
/// invalidate a perfectly good 850 KB JSON blob, and we can re-decode using
/// the existing `decodeCoolPoints` / `decodeWaterDispensers` helpers.
///
/// All filesystem work is funneled through `nonisolated` static methods so
/// callers from both the main actor and detached background tasks can use it
/// without crossing actor boundaries.
enum CoolMapCache {
    /// Stable disk keys for the two cached endpoints. Stored as filenames
    /// inside the cache directory.
    enum Key: String, Sendable {
        case allPoint
        case waterDispenser

        nonisolated fileprivate var filename: String { rawValue + ".json" }
    }

    /// Folder inside `~/Library/Caches` that holds the JSON blobs. The system
    /// is free to evict this on disk pressure, which is fine — we just refetch
    /// from the network on the next launch.
    nonisolated private static let cacheDir: URL = {
        let caches = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask)
        let dir = caches[0].appendingPathComponent("CoolMap", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        return dir
    }()

    /// Write a fresh JSON payload for `key` to disk atomically. Silently
    /// ignores write failures — caching is best-effort.
    nonisolated static func store(_ data: Data, for key: Key) {
        let url = cacheDir.appendingPathComponent(key.filename)
        do {
            try data.write(to: url, options: .atomic)
            print("[CoolMapCache] Cached \(data.count) bytes for \(key.rawValue) at \(url.path)")
        } catch {
            print("[CoolMapCache] Failed to cache \(key.rawValue): \(error)")
        }
    }

    /// Return the cached JSON payload for `key`, or `nil` if it doesn't exist
    /// or can't be read.
    nonisolated static func read(_ key: Key) -> Data? {
        let url = cacheDir.appendingPathComponent(key.filename)
        return try? Data(contentsOf: url)
    }

    /// Modification timestamp of the cache file for `key`, or `nil` when the
    /// file doesn't exist. Used to surface "last updated" age to the user.
    nonisolated static func lastUpdated(_ key: Key) -> Date? {
        let url = cacheDir.appendingPathComponent(key.filename)
        guard let attrs = try? FileManager.default.attributesOfItem(atPath: url.path),
              let date = attrs[.modificationDate] as? Date
        else { return nil }
        return date
    }

    /// The newest mod-date across both keys, used in the UI footer.
    nonisolated static func mostRecentUpdate() -> Date? {
        let dates = [Key.allPoint, .waterDispenser].compactMap { lastUpdated($0) }
        return dates.max()
    }

    /// Wipe both cached blobs. Not currently exposed in the UI but handy for
    /// debugging / force-refresh from the console.
    nonisolated static func clear() {
        for key in [Key.allPoint, .waterDispenser] {
            let url = cacheDir.appendingPathComponent(key.filename)
            try? FileManager.default.removeItem(at: url)
        }
    }
}
