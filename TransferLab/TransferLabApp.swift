import Sparkle
import SwiftUI

// Feed and links are baked into each build through Info.plist, like MacPacker's SUFeedURL and
// Constants.swift. A copy installed before the transfer keeps the old owner's URLs forever:
// that copy is what the test runs against.
private let info = Bundle.main.infoDictionary ?? [:]
private let slug = info["TLRepoSlug"] as? String ?? "?"
private let repo = "https://github.com/\(slug)"
private let feeds = [
    (name: "External feed (gist, stands in for MacPacker's S3)", url: info["SUFeedURL"] as? String ?? ""),
    (name: "Repo feed (raw.githubusercontent.com)", url: "https://raw.githubusercontent.com/\(slug)/main/appcast.xml"),
]
private let links = [
    ("Repository", repo),
    ("Releases", "\(repo)/releases"),
    ("Latest release", "\(repo)/releases/latest"),
    ("Privacy (blob/main/PRIVACY.md)", "\(repo)/blob/main/PRIVACY.md"),
    ("Report a bug (issues/new + template)", "\(repo)/issues/new?assignees=&labels=bug&projects=&template=bug_report.md&title="),
    ("Issue #1", "\(repo)/issues/1"),
    ("Discussions", "\(repo)/discussions"),
]

final class FeedChooser: NSObject, SPUUpdaterDelegate {
    // nil falls back to SUFeedURL from Info.plist.
    func feedURLString(for updater: SPUUpdater) -> String? {
        UserDefaults.standard.string(forKey: "feedURL")
    }
}

@main
struct TransferLabApp: App {
    private let chooser: FeedChooser
    private let updaterController: SPUStandardUpdaterController

    init() {
        let chooser = FeedChooser()
        self.chooser = chooser // Sparkle keeps its delegate weak
        updaterController = SPUStandardUpdaterController(startingUpdater: true, updaterDelegate: chooser, userDriverDelegate: nil)
    }

    var body: some Scene {
        Window("TransferLab", id: "main") {
            ContentView(updater: updaterController.updater)
        }
        .windowResizability(.contentSize)
        .commands {
            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") { updaterController.updater.checkForUpdates() }
            }
        }
    }
}

struct ContentView: View {
    let updater: SPUUpdater
    @AppStorage("feedURL") private var feedURL = feeds[0].url

    var body: some View {
        Form {
            Section("This build") {
                LabeledContent("Version", value: "\(info["CFBundleShortVersionString"] ?? "?") (\(info["CFBundleVersion"] ?? "?"))")
                LabeledContent("Built for", value: slug)
            }
            Section("Updates") {
                Picker("Feed", selection: $feedURL) {
                    ForEach(feeds, id: \.url) { Text($0.name).tag($0.url) }
                }
                Text(feedURL).font(.caption.monospaced()).textSelection(.enabled)
                Button("Check for Updates…") { updater.checkForUpdates() }
            }
            Section("Links baked into this build") {
                ForEach(links, id: \.1) { title, url in
                    Link(title, destination: URL(string: url)!)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 560)
    }
}
