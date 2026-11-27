import Foundation

/// 断点续播：key 为媒体直链，value 为 "位置毫秒/总时长毫秒"。
/// 规则同 Android 版：看过 15 秒以上、离结尾还有 30 秒以上才记；看到结尾清除。
enum Prefs {

    private static let minPosMs = 15000
    private static let tailMs = 30000
    private static let lastServerKey = "__lastServer"

    private static var store: UserDefaults { return UserDefaults.standard }

    /// 有断点返回毫秒，否则 0。
    static func position(for url: String) -> Int {
        guard let v = store.string(forKey: url) else { return 0 }
        let pos = v.components(separatedBy: "/").first ?? v
        return Int(pos) ?? 0
    }

    static func save(url: String, positionMs: Int, durationMs: Int) {
        if positionMs <= minPosMs || durationMs <= 0 || durationMs - positionMs <= tailMs {
            clear(url: url)
            return
        }
        store.set("\(positionMs)/\(durationMs)", forKey: url)
    }

    static func clear(url: String) {
        if store.object(forKey: url) != nil {
            store.removeObject(forKey: url)
        }
    }

    /// 上次用的服务器 controlUrl，用于启动时自动重进。
    static func lastServer() -> String {
        return store.string(forKey: lastServerKey) ?? ""
    }

    static func setLastServer(_ controlUrl: String) {
        store.set(controlUrl, forKey: lastServerKey)
    }
}
