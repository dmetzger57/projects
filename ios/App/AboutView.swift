import SwiftUI

/// Repository link, license and third-party acknowledgements. Same content as `proj about` and the
/// web UI's /about page (src/projkit/about.py).
enum About {
    static let repoURL = URL(string: "https://github.com/dmetzger57/projects")!

    /// The project's MIT license, bundled as LICENSE.txt (a copy of the repo's LICENSE; a test keeps
    /// them identical).
    static var licenseText: String {
        guard let url = Bundle.main.url(forResource: "LICENSE", withExtension: "txt"),
              let text = try? String(contentsOf: url, encoding: .utf8) else { return "MIT License" }
        return text
    }

    static let thirdPartyNote = "The app uses only Apple frameworks: no third-party Swift packages or CocoaPods. The `proj` command line and web UI list their own components with `proj about`."

    #if os(macOS)
    /// The standard About panel, with the repository link and license text in its credits area.
    @MainActor static func showPanel() {
        let body = NSFont.systemFont(ofSize: NSFont.smallSystemFontSize)
        let credits = NSMutableAttributedString()
        credits.append(NSAttributedString(string: "Source code: ", attributes: [.font: body, .foregroundColor: NSColor.labelColor]))
        credits.append(NSAttributedString(string: repoURL.absoluteString, attributes: [.font: body, .link: repoURL]))
        credits.append(NSAttributedString(string: "\n\n" + licenseText + "\n" + thirdPartyNote.replacingOccurrences(of: "`", with: ""),
                                          attributes: [.font: body, .foregroundColor: NSColor.secondaryLabelColor]))
        NSApplication.shared.orderFrontStandardAboutPanel(options: [.credits: credits])
        NSApplication.shared.activate()
    }
    #endif
}

struct AboutLicenseView: View {
    var body: some View {
        Form {
            Section {
                Link(destination: About.repoURL) {
                    Label("Source Code on GitHub", systemImage: "chevron.left.forwardslash.chevron.right")
                }
            } footer: {
                Text(About.repoURL.absoluteString)
            }
            Section("License") {
                Text(About.licenseText)
                    .font(.footnote.monospaced())
                    .textSelection(.enabled)
            }
            Section("Third-Party Components") {
                Text(LocalizedStringKey(About.thirdPartyNote))
                    .font(.footnote)
            }
        }
        .formStyle(.grouped)
        .navigationTitle("License & Acknowledgements")
        #if os(iOS)
        .navigationBarTitleDisplayMode(.inline)
        #endif
    }
}
