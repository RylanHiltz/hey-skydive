import Foundation

// This session intercepts every request. No credentials or network are needed.
private final class Fixture: URLProtocol {
    static var code = 200
    static var body = ""
    override class func canInit(with request: URLRequest) -> Bool { true }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func startLoading() {
        precondition(request.url?.absoluteString == "https://api.github.com/repos/example/companion/releases/latest")
        precondition(request.httpMethod == "GET" && request.httpBody == nil)
        if Self.code == 0 {
            client?.urlProtocol(self, didFailWithError: URLError(.notConnectedToInternet))
            return
        }
        let response = HTTPURLResponse(url: request.url!, statusCode: Self.code, httpVersion: nil, headerFields: nil)!
        client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(Self.body.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
    override func stopLoading() {}
}

@main enum UpdateTests {
    static func main() async {
        for invalid in ["", "name", "org/..", "org/.", "org/name/path", "https://github.com/org/name",
                        "org/name?test", "org/@name", "org/name#frag", "org/ bad"] {
            precondition(ReleaseSource(invalid) == nil, invalid)
        }
        let source = ReleaseSource("example/companion")!
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [Fixture.self]
        let session = URLSession(configuration: config)
        defer { session.invalidateAndCancel() }
        let base = "https://github.com/example/companion/releases/tag/"
        func check(_ tag: String, page: String? = nil, draft: Bool = false, preview: Bool = false,
                   status: Int = 200, malformed: Bool = false) async -> ReleaseSource.Status {
            Fixture.code = status
            Fixture.body = malformed ? "{}" : """
            {"tag_name":"\(tag)", "html_url":"\(page ?? base + tag)", "draft":\(draft), "prerelease":\(preview)}
            """
            return await source.check(installed: "1.8", session: session)
        }
        for tag in ["v1.10", "1.8.1", "V2.0.0"] {
            let result = await check(tag)
            precondition(result == .available(tag, URL(string: base + tag)!))
        }
        for tag in ["1.7.99", "v1.8.0", "1.8"] {
            let result = await check(tag)
            precondition(result == .current)
        }
        func unavailable(_ result: ReleaseSource.Status) {
            guard case .failed = result else { fatalError("Unexpected result: \(result)") }
        }
        for code in [0, 301, 403, 404, 429, 500] { unavailable(await check("2.0", status: code)) }
        for tag in ["1.9-beta", "vnext", "2..0", "2.0/other"] { unavailable(await check(tag)) }
        unavailable(await check("2.0", draft: true))
        unavailable(await check("2.0", preview: true))
        unavailable(await check("2.0", malformed: true))
        unavailable(await check("2.0", page: "https://github.com/example/other/releases/tag/2.0"))
        unavailable(await check("2.0", page: "https://example.org/"))
        print("Offline release checks passed.")
    }
}
