import Foundation
#if SWIFT_PACKAGE
import GuardCore
#endif

enum ReleaseUpdateClient {
    enum Failure: Error { case invalidResponse }

    static func check(currentVersion: ReleaseVersion) async throws -> ReleaseNotice? {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.urlCache = nil
        configuration.urlCredentialStorage = nil
        configuration.httpCookieStorage = nil
        configuration.httpShouldSetCookies = false
        configuration.timeoutIntervalForRequest = 10
        configuration.timeoutIntervalForResource = 15
        let session = URLSession(configuration: configuration)
        defer { session.finishTasksAndInvalidate() }
        var request = URLRequest(url: ReleaseFeed.endpoint, cachePolicy: .reloadIgnoringLocalCacheData)
        request.httpShouldHandleCookies = false
        request.setValue("application/vnd.github+json", forHTTPHeaderField: "Accept")
        request.setValue("2026-03-10", forHTTPHeaderField: "X-GitHub-Api-Version")
        request.setValue("AntiClaude/\(currentVersion.display)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await session.data(for: request)
        guard let response = response as? HTTPURLResponse, response.statusCode == 200,
              response.url?.scheme == "https", response.url?.host == "api.github.com",
              data.count <= 2_000_000 else { throw Failure.invalidResponse }
        return try ReleaseFeed.newerRelease(in: data, than: currentVersion)
    }
}
