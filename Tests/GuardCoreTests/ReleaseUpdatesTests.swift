import Foundation
import Testing
@testable import GuardCore

struct ReleaseUpdatesTests {
    private func entry(_ tag: String, url: String? = nil, draft: Bool = false, prerelease: Bool = false) -> [String: Any] {
        ["tag_name": tag, "html_url": url ?? "https://github.com/orpheus-ui/anti-claude/releases/tag/\(tag)",
         "draft": draft, "prerelease": prerelease]
    }

    @Test func numericPrereleasesSortBeforeTheStableRelease() throws {
        let strings = ["0.2.0-preview.2", "0.2.0-preview.10", "0.2.0", "0.10.0"]
        let versions = try strings.map { try #require(ReleaseVersion($0)) }
        #expect(versions == versions.sorted())
        #expect(ReleaseVersion("v1.0.0+build.1") == ReleaseVersion("1.0.0+build.2"))
    }

    @Test func stableChannelIgnoresDraftsAndPrereleases() throws {
        let data = try JSONSerialization.data(withJSONObject: [
            entry("v0.3.0"), entry("v0.4.0", draft: true),
            entry("v0.5.0-preview.1", prerelease: true), entry("v0.2.1")
        ])
        let current = try #require(ReleaseVersion("0.2.0"))
        #expect(try ReleaseFeed.newerRelease(in: data, than: current)?.version == ReleaseVersion("0.3.0"))
    }

    @Test func installedPrereleaseFindsTheRenamedStableRelease() throws {
        let installed = try #require(ReleaseVersion("0.2.0-preview.2"))
        let data = try JSONSerialization.data(withJSONObject: [
            entry("v0.2.0-preview.2", prerelease: true), entry("v0.2.0")
        ])
        let update = try ReleaseFeed.newerRelease(in: data, than: installed)
        let notice = try #require(update)
        #expect(notice.version == ReleaseVersion("0.2.0"))
        #expect(notice.pageURL.lastPathComponent == "v0.2.0")
        #expect(try ReleaseFeed.newerRelease(in: data, than: notice.version) == nil)
    }

    @Test(arguments: [
        "https://evil.invalid/orpheus-ui/anti-claude/releases/tag/v0.3.0",
        "https://example@github.com/orpheus-ui/anti-claude/releases/tag/v0.3.0",
        "https://github.com/orpheus-ui/other/releases/tag/v0.3.0",
        "https://github.com/orpheus-ui/anti-claude/releases/tag/v0.4.0",
        "https://github.com/orpheus-ui/anti-claude/releases/tag/v0.3.0?next=https://evil.invalid",
        "http://github.com/orpheus-ui/anti-claude/releases/tag/v0.3.0"
    ])
    func untrustedReleaseLinksNeverBecomeUpdateActions(_ url: String) throws {
        let data = try JSONSerialization.data(withJSONObject: [entry("v0.3.0", url: url)])
        let current = try #require(ReleaseVersion("0.2.0-preview.1"))
        #expect(try ReleaseFeed.newerRelease(in: data, than: current) == nil)
    }
}
