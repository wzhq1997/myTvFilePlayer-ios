import Foundation

/// 同步 HTTP（阻塞）。调用方必须在后台队列。
/// iOS 端没有 Android 的 StrictMode 限制，但阻塞主线程会卡 UI，这一点同样要守。
enum Http {

    static func getText(_ urlString: String, timeout: TimeInterval = 8) -> String? {
        guard let url = URL(string: urlString) else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = timeout
        req.setValue("close", forHTTPHeaderField: "Connection")
        return perform(req, timeout: timeout + 6)
    }

    static func postSoap(_ urlString: String,
                         body: String,
                         soapAction: String,
                         timeout: TimeInterval = 20) -> String? {
        guard let url = URL(string: urlString) else { return nil }
        var req = URLRequest(url: url)
        req.httpMethod = "POST"
        req.timeoutInterval = timeout
        req.setValue("text/xml; charset=\"utf-8\"", forHTTPHeaderField: "Content-Type")
        req.setValue("\"\(soapAction)\"", forHTTPHeaderField: "SOAPACTION")
        req.setValue("close", forHTTPHeaderField: "Connection")
        req.httpBody = body.data(using: .utf8)
        return perform(req, timeout: timeout + 6)
    }

    private static func perform(_ req: URLRequest, timeout: TimeInterval) -> String? {
        let sem = DispatchSemaphore(value: 0)
        var result: String?
        let task = URLSession.shared.dataTask(with: req) { data, resp, _ in
            if let http = resp as? HTTPURLResponse, http.statusCode == 200, let d = data {
                result = String(data: d, encoding: .utf8)
            }
            sem.signal()
        }
        task.resume()
        _ = sem.wait(timeout: .now() + timeout)
        return result
    }
}

/// 后台队列小工具：把阻塞工作丢到串行队列，结果回主线程。
enum Async {

    static let net = DispatchQueue(label: "com.wzhq.tvfileplayer.net", qos: .userInitiated)

    static func work(_ block: @escaping () -> Void) {
        net.async(execute: block)
    }

    static func main(_ block: @escaping () -> Void) {
        if Thread.isMainThread {
            block()
        } else {
            DispatchQueue.main.async(execute: block)
        }
    }

    /// 延时回主线程
    static func main(after seconds: Double, _ block: @escaping () -> Void) {
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: block)
    }
}
