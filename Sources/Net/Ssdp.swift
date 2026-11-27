import Foundation
import Darwin

/// SSDP 发现：M-SEARCH 组播到 239.255.255.250:1900，收单播响应里的 LOCATION。
/// 全程 BSD socket，无三方库。iOS 没有 Android 的 MulticastLock，不需要额外申请。
enum Ssdp {

    static let multicastHost = "239.255.255.250"
    static let multicastPort: UInt16 = 1900

    /// 阻塞调用，必须在后台队列执行。返回所有能解析出 ContentDirectory 的服务器。
    static func discover(timeout: TimeInterval) -> [DlnaServer] {
        var out: [DlnaServer] = []
        let fd = socket(AF_INET, SOCK_DGRAM, 0)
        if fd < 0 { return out }
        defer { close(fd) }

        // 允许组播出包、关掉自收；TTL 2 足够覆盖同一个二层网络
        var loop: Int32 = 0
        setsockopt(fd, IPPROTO_IP, IP_MULTICAST_LOOP, &loop, socklen_t(MemoryLayout<Int32>.size))
        var ttl: UInt8 = 2
        setsockopt(fd, IPPROTO_IP, IP_MULTICAST_TTL, &ttl, socklen_t(MemoryLayout<UInt8>.size))

        // 收包超时 1 秒，靠外层 deadline 控制总时长
        var tv = timeval(tv_sec: 1, tv_usec: 0)
        setsockopt(fd, SOL_SOCKET, SO_RCVTIMEO, &tv, socklen_t(MemoryLayout<timeval>.size))

        var dst = sockaddr_in()
        dst.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
        dst.sin_family = sa_family_t(AF_INET)
        dst.sin_port = multicastPort.bigEndian
        dst.sin_addr.s_addr = inet_addr(multicastHost)

        let targets = [
            "urn:schemas-upnp-org:device:MediaServer:1",
            "upnp:rootdevice",
            "ssdp:all"
        ]
        for st in targets {
            let msg = "M-SEARCH * HTTP/1.1\r\n"
                + "HOST: 239.255.255.250:1900\r\n"
                + "MAN: \"ssdp:discover\"\r\n"
                + "MX: 2\r\n"
                + "ST: \(st)\r\n\r\n"
            let bytes = Array(msg.utf8)
            for _ in 0..<2 {
                bytes.withUnsafeBufferPointer { bp in
                    guard let base = bp.baseAddress else { return }
                    withUnsafeMutablePointer(to: &dst) { p in
                        p.withMemoryRebound(to: sockaddr.self, capacity: 1) { sa in
                            _ = sendto(fd, base, bp.count, 0, sa,
                                       socklen_t(MemoryLayout<sockaddr_in>.size))
                        }
                    }
                }
                usleep(120000)
            }
        }

        let deadline = Date().addingTimeInterval(timeout)
        var seen = Set<String>()
        var buf = [UInt8](repeating: 0, count: 4096)

        while Date() < deadline {
            var from = sockaddr()
            var fromLen = socklen_t(MemoryLayout<sockaddr>.size)
            let n = buf.withUnsafeMutableBytes { raw -> Int in
                guard let base = raw.baseAddress else { return -1 }
                return recvfrom(fd, base, raw.count, 0, &from, &fromLen)
            }
            if n <= 0 {
                usleep(20000)
                continue
            }
            let resp = String(data: Data(buf[0..<n]), encoding: .utf8) ?? ""
            guard let loc = header(resp, "LOCATION"), !loc.isEmpty else { continue }
            if seen.contains(loc) { continue }
            seen.insert(loc)
            if let server = UpnpClient.loadDescription(loc) {
                out.append(server)
            }
        }
        return out
    }

    /// 从 SSDP 响应头取字段（大小写不敏感）。
    static func header(_ resp: String, _ name: String) -> String? {
        for line in resp.components(separatedBy: "\r\n") {
            guard let colon = line.firstIndex(of: ":") else { continue }
            let key = line[line.startIndex..<colon].trimmingCharacters(in: .whitespaces)
            if key.lowercased() == name.lowercased() {
                return String(line[line.index(after: colon)...])
                    .trimmingCharacters(in: .whitespaces)
            }
        }
        return nil
    }
}
