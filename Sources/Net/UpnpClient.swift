import Foundation

struct BrowseResult {
    var items: [MediaItem] = []
    var totalMatches: Int = 0
    var numberReturned: Int = 0
}

/// ContentDirectory:1 的 SOAP Browse 与 DIDL-Lite 解析。
enum UpnpClient {

    static let contentDirectory = "urn:schemas-upnp-org:service:ContentDirectory:1"

    /// 拉设备描述，找 ContentDirectory 的 controlURL。不是媒体服务器返回 nil。
    static func loadDescription(_ location: String) -> DlnaServer? {
        guard let xml = Http.getText(location) else { return nil }
        guard let root = XmlNode.parse(xml) else { return nil }

        var s = DlnaServer()
        s.location = location

        if let n = root.firstDescendant("friendlyName") {
            let t = n.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !t.isEmpty { s.friendlyName = t }
        }
        if let n = root.firstDescendant("modelName") {
            s.modelName = n.text.trimmingCharacters(in: .whitespacesAndNewlines)
        }
        if let n = root.firstDescendant("UDN") {
            s.udn = n.text.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        var control: String?
        for svc in root.allDescendants("service") {
            let type = (svc.child("serviceType")?.text ?? "").lowercased()
            if type.contains("contentdirectory") {
                if let c = svc.child("controlURL")?.text {
                    let t = c.trimmingCharacters(in: .whitespacesAndNewlines)
                    if !t.isEmpty {
                        control = t
                        break
                    }
                }
            }
        }
        guard let raw = control else { return nil }

        s.controlUrl = resolve(location, raw)
        if s.friendlyName.isEmpty {
            s.friendlyName = s.modelName.isEmpty ? "DLNA 服务器" : s.modelName
        }
        return s
    }

    /// 相对 controlURL 转绝对。
    static func resolve(_ base: String, _ rel: String) -> String {
        let lower = rel.lowercased()
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") { return rel }
        guard let baseUrl = URL(string: base),
              let url = URL(string: rel, relativeTo: baseUrl) else { return rel }
        return url.absoluteString
    }

    /// BrowseDirectChildren。阻塞，后台调用。
    static func browse(_ server: DlnaServer,
                       objectId: String,
                       startIndex: Int,
                       requestCount: Int) -> BrowseResult? {
        let body = "<?xml version=\"1.0\" encoding=\"utf-8\"?>"
            + "<s:Envelope xmlns:s=\"http://schemas.xmlsoap.org/soap/envelope/\""
            + " s:encodingStyle=\"http://schemas.xmlsoap.org/soap/encoding/\"><s:Body>"
            + "<u:Browse xmlns:u=\"\(contentDirectory)\">"
            + "<ObjectID>\(Util.escapeXml(objectId))</ObjectID>"
            + "<BrowseFlag>BrowseDirectChildren</BrowseFlag>"
            + "<Filter>*</Filter>"
            + "<StartingIndex>\(startIndex)</StartingIndex>"
            + "<RequestedCount>\(requestCount)</RequestedCount>"
            + "<SortCriteria></SortCriteria>"
            + "</u:Browse></s:Body></s:Envelope>"

        guard let resp = Http.postSoap(server.controlUrl,
                                       body: body,
                                       soapAction: contentDirectory + "#Browse") else {
            return nil
        }
        guard let root = XmlNode.parse(resp) else { return nil }

        var r = BrowseResult()
        if let n = root.firstDescendant("TotalMatches") {
            r.totalMatches = Int(n.text.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        }
        if let n = root.firstDescendant("NumberReturned") {
            r.numberReturned = Int(n.text.trimmingCharacters(in: .whitespacesAndNewlines)) ?? 0
        }
        // Result 里是被转义（或 CDATA）的 DIDL-Lite，XMLParser 已解一层
        if let n = root.firstDescendant("Result") {
            if !n.text.isEmpty { r.items = parseDidl(n.text) }
        }
        if r.numberReturned <= 0 { r.numberReturned = r.items.count }
        if r.totalMatches < r.numberReturned { r.totalMatches = r.items.count }
        return r
    }

    /// 解析 DIDL-Lite 的顶层 container / item。
    static func parseDidl(_ didl: String) -> [MediaItem] {
        guard let root = XmlNode.parse(didl) else { return [] }
        var out: [MediaItem] = []
        for node in root.children {
            if node.isNamed("container") || node.isNamed("item") {
                if let item = mediaItem(from: node) { out.append(item) }
            }
        }
        return out
    }

    private static func mediaItem(from n: XmlNode) -> MediaItem? {
        var it = MediaItem()
        it.isContainer = n.isNamed("container")
        it.id = n.attrs["id"] ?? ""
        it.parentId = n.attrs["parentID"] ?? ""
        it.childCount = Int(n.attrs["childCount"] ?? "") ?? 0

        it.title = (n.child("title")?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        it.upnpClass = (n.child("class")?.text ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        for res in n.allChildren("res") {
            let url = res.text.trimmingCharacters(in: .whitespacesAndNewlines)
            if url.isEmpty { continue }
            it.resUrl = url
            it.protocolInfo = res.attrs["protocolInfo"] ?? ""
            it.mime = Util.mimeOf(it.protocolInfo)
            it.durationMs = Util.parseDuration(res.attrs["duration"])
            it.size = Int64(res.attrs["size"] ?? "") ?? 0
            break
        }

        if it.title.isEmpty {
            it.title = it.isContainer ? "(未命名目录)" : "(未命名)"
        }
        if !it.isContainer && it.resUrl.isEmpty { return nil }
        return it
    }
}
