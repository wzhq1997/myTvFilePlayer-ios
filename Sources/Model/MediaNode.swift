import Foundation

/// 一个 DLNA 媒体服务器（UPnP MediaServer + ContentDirectory）。
struct DlnaServer {
    var location: String = ""
    var friendlyName: String = ""
    var modelName: String = ""
    var udn: String = ""
    var controlUrl: String = ""
}

/// DIDL-Lite 里的 container / item。
struct MediaItem {
    var isContainer: Bool = false
    var id: String = ""
    var parentId: String = ""
    var childCount: Int = 0
    var title: String = ""
    var upnpClass: String = ""
    var resUrl: String = ""
    var protocolInfo: String = ""
    var mime: String = ""
    var durationMs: Int = 0
    var size: Int64 = 0

    var isVideo: Bool { return upnpClass.lowercased().contains("videoitem") }
    var isAudio: Bool { return upnpClass.lowercased().contains("audioitem") }
    var isImage: Bool { return upnpClass.lowercased().contains("imageitem") }

    /// 目录在前，同类按自然序。
    static func sorted(_ list: [MediaItem]) -> [MediaItem] {
        return list.sorted { a, b in
            if a.isContainer != b.isContainer { return a.isContainer }
            return Util.compareNatural(a.title, b.title) < 0
        }
    }
}

enum Util {

    // MARK: - 自然排序

    private static func isDigit(_ c: Character) -> Bool {
        return c >= "0" && c <= "9"
    }

    private static func trimLeadingZeros(_ s: String) -> String {
        var i = s.startIndex
        while i < s.index(before: s.endIndex) && s[i] == "0" {
            i = s.index(after: i)
        }
        return String(s[i...])
    }

    /// "1" < "2" < "10"，"第2集" < "第10集"，前导 0 不影响数值比较。
    static func compareNatural(_ a0: String, _ b0: String) -> Int {
        let a = Array(a0)
        let b = Array(b0)
        var i = 0
        var j = 0
        while i < a.count && j < b.count {
            let ca = a[i]
            let cb = b[j]
            if isDigit(ca) && isDigit(cb) {
                let si = i
                let sj = j
                while i < a.count && isDigit(a[i]) { i += 1 }
                while j < b.count && isDigit(b[j]) { j += 1 }
                let na = String(a[si..<i])
                let nb = String(b[sj..<j])
                let ta = trimLeadingZeros(na)
                let tb = trimLeadingZeros(nb)
                if ta.count != tb.count { return ta.count - tb.count }
                let c = ta.compare(tb)
                if c != .orderedSame {
                    return c == .orderedAscending ? -1 : 1
                }
                return na.count - nb.count
            }
            let la = String(ca).lowercased()
            let lb = String(cb).lowercased()
            if la != lb {
                return la < lb ? -1 : 1
            }
            i += 1
            j += 1
        }
        return (a.count - i) - (b.count - j)
    }

    // MARK: - 格式化

    /// 毫秒 → "12:34" / "1:02:03"
    static func formatTime(_ ms: Int) -> String {
        let v = max(0, ms)
        let total = v / 1000
        let h = total / 3600
        let m = (total % 3600) / 60
        let s = total % 60
        if h > 0 {
            return String(format: "%d:%02d:%02d", h, m, s)
        }
        return String(format: "%02d:%02d", m, s)
    }

    /// 字节 → "512.3 MB"
    static func formatSize(_ bytes: Int64) -> String {
        if bytes <= 0 { return "" }
        if bytes >= 1073741824 {
            return String(format: "%.2f GB", Double(bytes) / 1073741824.0)
        }
        if bytes >= 1048576 {
            return String(format: "%.1f MB", Double(bytes) / 1048576.0)
        }
        if bytes >= 1024 {
            return String(format: "%.0f KB", Double(bytes) / 1024.0)
        }
        return "\(bytes) B"
    }

    /// DIDL 的 "00:23:15.000" → 毫秒
    static func parseDuration(_ d0: String?) -> Int {
        guard let d0 = d0 else { return 0 }
        var d = d0.trimmingCharacters(in: .whitespacesAndNewlines)
        if d.isEmpty { return 0 }
        if let dot = d.range(of: ".") {
            d = String(d[d.startIndex..<dot.lowerBound])
        }
        var v = 0
        var n = 0
        for part in d.components(separatedBy: ":") {
            let s = part.trimmingCharacters(in: .whitespaces)
            if s.isEmpty { continue }
            guard let num = Int(s) else { return 0 }
            v = v * 60 + num
            n += 1
        }
        if n == 0 { return 0 }
        return v * 1000
    }

    static func escapeXml(_ s: String) -> String {
        var out = ""
        out.reserveCapacity(s.count + 16)
        for c in s {
            switch c {
            case "<": out += "&lt;"
            case ">": out += "&gt;"
            case "&": out += "&amp;"
            case "\"": out += "&quot;"
            case "'": out += "&apos;"
            default: out.append(c)
            }
        }
        return out
    }

    /// protocolInfo 形如 http-get:*:video/mp4:DLNA.ORG_PN=...，第 3 段是 mime。
    static func mimeOf(_ protocolInfo: String?) -> String {
        guard let p = protocolInfo else { return "" }
        let parts = p.components(separatedBy: ":")
        if parts.count >= 3 {
            return parts[2].trimmingCharacters(in: .whitespaces)
        }
        return ""
    }
}
