import Foundation

/// 极简 XML DOM：把 XMLParser(SAX) 的结果攒成一棵树。
/// UPnP 的 rootDesc 与 DIDL-Lite 都是小文档，树形遍历比状态机可靠。
final class XmlNode {
    var name: String = ""
    var attrs: [String: String] = [:]
    var text: String = ""
    var children: [XmlNode] = []

    func isNamed(_ n: String) -> Bool {
        return name.lowercased() == n.lowercased()
    }

    func child(_ n: String) -> XmlNode? {
        for c in children where c.isNamed(n) { return c }
        return nil
    }

    func allChildren(_ n: String) -> [XmlNode] {
        return children.filter { $0.isNamed(n) }
    }

    /// 深度优先找第一个同名后代（不含自身）。
    func firstDescendant(_ n: String) -> XmlNode? {
        for c in children {
            if c.isNamed(n) { return c }
            if let r = c.firstDescendant(n) { return r }
        }
        return nil
    }

    func allDescendants(_ n: String) -> [XmlNode] {
        var out: [XmlNode] = []
        for c in children {
            if c.isNamed(n) { out.append(c) }
            out.append(contentsOf: c.allDescendants(n))
        }
        return out
    }

    static func parse(_ string: String) -> XmlNode? {
        guard let data = string.data(using: .utf8), !data.isEmpty else { return nil }
        let builder = XmlBuilder()
        let parser = XMLParser(data: data)
        parser.delegate = builder
        parser.shouldProcessNamespaces = false
        parser.shouldReportNamespacePrefixes = false
        parser.shouldResolveExternalEntities = false
        _ = parser.parse()
        return builder.root
    }
}

private final class XmlBuilder: NSObject, XMLParserDelegate {

    var root: XmlNode?
    private var stack: [XmlNode] = []

    /// "dc:title" → "title"
    private func localName(_ n: String) -> String {
        if let i = n.firstIndex(of: ":") {
            return String(n[n.index(after: i)...])
        }
        return n
    }

    func parser(_ parser: XMLParser,
                didStartElement elementName: String,
                namespaceURI: String?,
                qualifiedName qName: String?,
                attributes attributeDict: [String: String] = [:]) {
        let node = XmlNode()
        node.name = localName(elementName)
        node.attrs = attributeDict
        if let parent = stack.last {
            parent.children.append(node)
        } else if root == nil {
            root = node
        }
        stack.append(node)
    }

    func parser(_ parser: XMLParser,
                didEndElement elementName: String,
                namespaceURI: String?,
                qualifiedName qName: String?) {
        if !stack.isEmpty { stack.removeLast() }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) {
        if let cur = stack.last { cur.text += string }
    }

    /// CDATA 段不会走 foundCharacters，必须单独接。
    func parser(_ parser: XMLParser, foundCDATA CDATABlock: Data) {
        if let cur = stack.last, let s = String(data: CDATABlock, encoding: .utf8) {
            cur.text += s
        }
    }
}
