import Metal
import SwiftUI

/// Which version this is, what it runs on and whose it is. Opens from the HackerZ menu and the start screen.
struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var hasCopied = false

    /// scripts/bundle.py writes these. Started from Terminal there is no app around the game, and nothing to read.
    private static func note(_ key: String) -> String? { Bundle.main.object(forInfoDictionaryKey: key) as? String }
    private static let version = note("CFBundleShortVersionString").map { "Version \($0)" } ?? "In development"

    /// Technical details, the ones worth adding to a bug report first.
    private static let facts: [(String, String)] = {
        let system = ProcessInfo.processInfo, graphics = MTLCreateSystemDefaultDevice()
        return [
            note("HackerZBuild").map { ("Build", $0) },
            ("System", "macOS " + system.operatingSystemVersionString.replacing("Version ", with: "")),
            ("Mac", "\(chip), \(system.processorCount) cores, \(system.physicalMemory >> 30) GB memory"),
            ("Graphics", graphics.map { "\($0.name), Metal\($0.supportsFamily(.metal4) ? " 4" : "")" } ?? "unknown"),
            ("Engine", "RealityKit and SwiftUI, written in " + (note("HackerZSwift") ?? "Swift")),
            ("Sound", "AVFAudio, calculated while you play"),
            ("Voices", "Kokoro-82M, recorded ahead of time"),
            ("Made with", "Blender for the models"),
            ("Saved game", (SaveFile().url.path as NSString).abbreviatingWithTildeInPath),
            ("Source", "github.com/HendrikReh/HackerZ"),
        ].compactMap { $0 }
    }()

    private static var chip: String {
        var length = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &length, nil, 0)
        var name = [UInt8](repeating: 0, count: length)
        sysctlbyname("machdep.cpu.brand_string", &name, &length, nil, 0)
        return String(decoding: name.prefix { $0 != 0 }, as: UTF8.self)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(spacing: 18) {
                Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("HACKER\(Text("Z").foregroundStyle(Theme.cyan))").font(.system(size: 40, weight: .black, design: .monospaced))
                        .accessibilityLabel("HackerZ").accessibilityAddTraits(.isHeader)
                    Text(Self.version).font(Theme.heading).foregroundStyle(Theme.amber)
                    Text("Break in. Copy one record. Get out.\nA cyberpunk hacking game for the Mac.").font(Theme.prose).lineSpacing(2).fixedSize().padding(.top, 3)
                }
            }
            Panel(title: "Technical") {
                Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 18, verticalSpacing: 7) {
                    ForEach(Self.facts, id: \.0) { fact in
                        GridRow {
                            Text(fact.0).foregroundStyle(Theme.dim)
                            Text(fact.1).textSelection(.enabled).fixedSize()
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                if let copyright = Self.note("NSHumanReadableCopyright") { Text(copyright).font(Theme.body.weight(.semibold)) }
                Text("Kokoro-82M is an open speech model, licensed under Apache 2.0.\nThe game works offline and sends nothing anywhere.")
                    .font(Theme.small).foregroundStyle(Theme.dim).lineSpacing(3)
            }
            HStack(spacing: 10) {
                Spacer()
                Button(hasCopied ? "Copied" : "Copy Technical Info", action: copy).buttonStyle(NeonButton(color: Theme.dim, isLarge: true))
                Button("Close") { dismiss() }.buttonStyle(NeonButton(isLarge: true)).keyboardShortcut(.defaultAction)
            }
        }
        .padding(26)
        .frame(width: 620)
        .background(Theme.background)
        .foregroundStyle(Theme.text).font(Theme.body)
        .preferredColorScheme(.dark)
        // Esc closes it too. A button can only have one key.
        .background { Button("Close") { dismiss() }.keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true) }
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString("HackerZ, \(Self.version)\n" + Self.facts.map { "\($0.0): \($0.1)" }.joined(separator: "\n"), forType: .string)
        hasCopied = true
    }
}
