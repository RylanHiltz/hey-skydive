import Foundation

struct ReleaseSource: Equatable, Sendable {
    let repository: String

    init?(_ repository: String) {
        guard repository.wholeMatch(of: #/[A-Za-z0-9][A-Za-z0-9-]{0,38}\/[A-Za-z0-9_.-]{1,100}/#) != nil,
              !repository.hasSuffix("/."), !repository.hasSuffix("/..") else { return nil }
        self.repository = repository
    }

    var endpoint: URL {
        URL(string: "https://api.github.com/repos/\(repository)/releases/latest")!
    }

    enum Status: Equatable {
        case idle, checking, current, available(String, URL), failed(String)
    }

    private struct Release: Decodable {
        let tag_name: String
        let draft: Bool
        let prerelease: Bool
        let html_url: String
    }

    // Compare numeric components so v1.10 follows 1.9 and 1.8 equals 1.8.0.
    private static func version(_ tag: String) -> [Int]? {
        guard tag.wholeMatch(of: #/[vV]?[0-9]{1,9}(\.[0-9]{1,9}){1,2}/#) != nil else { return nil }
        let numbers = tag.drop(while: { $0 == "v" || $0 == "V" }).split(separator: ".").compactMap { Int($0) }
        return numbers.count == 2 ? numbers + [0] : numbers
    }

    func check(installed: String, session: URLSession) async -> Status {
        var request = URLRequest(url: endpoint, timeoutInterval: 12)
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("Hey-Skydive", forHTTPHeaderField: "User-Agent")
        do {
            let (data, response) = try await session.data(for: request)
            switch (response as? HTTPURLResponse)?.statusCode {
            case 404: return .failed("No public release found. Check the repository and its releases.")
            case 403, 429: return .failed("GitHub limited this request. Try again later.")
            case 200: break
            default: return .failed("GitHub is unavailable. Try again later.")
            }
            guard let release = try? JSONDecoder().decode(Release.self, from: data),
                  !release.draft, !release.prerelease,
                  let current = Self.version(installed), let latest = Self.version(release.tag_name),
                  let page = URL(string: "https://github.com/\(repository)/releases/tag/\(release.tag_name)"),
                  release.html_url.lowercased() == page.absoluteString.lowercased()
            else { return .failed("Couldn’t verify a stable release for this repository.") }
            return current.lexicographicallyPrecedes(latest) ? .available(release.tag_name, page) : .current
        } catch {
            return .failed("Couldn’t reach GitHub. Check your connection and try again.")
        }
    }

    // A moved repository must be configured explicitly.
    private final class NoRedirects: NSObject, URLSessionTaskDelegate {
        func urlSession(_ session: URLSession, task: URLSessionTask,
                        willPerformHTTPRedirection response: HTTPURLResponse, newRequest request: URLRequest,
                        completionHandler: @escaping (URLRequest?) -> Void) {
            completionHandler(nil)
        }
    }

    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.httpCookieStorage = nil
        config.urlCredentialStorage = nil
        return URLSession(configuration: config, delegate: NoRedirects(), delegateQueue: nil)
    }()
}
