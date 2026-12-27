import Metal
import SwiftUI

/// Which version this is, what it runs on and whose it is. Opens from the HackerZ menu and the start screen.
/// Looks like the one in Skarnfall.
struct AboutView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var hasCopied = false

    /// scripts/bundle.py writes these. Started from Terminal there is no app around the game, and nothing to read.
    private static func note(_ key: String) -> String? { Bundle.main.object(forInfoDictionaryKey: key) as? String }
    private static let version = note("CFBundleShortVersionString").map { "Version \($0)" } ?? "In development"

    private static let system = "macOS " + ProcessInfo.processInfo.operatingSystemVersionString.replacing("Version ", with: "")
    private static let graphics = MTLCreateSystemDefaultDevice().map { "\($0.name), Metal\($0.supportsFamily(.metal4) ? " 4" : "")" } ?? "unknown"

    private static let facts = [
        ("System", String(system.prefix { $0 != "(" }).trimmingCharacters(in: .whitespaces)),
        ("Graphics", graphics),
        ("Engine", "RealityKit and SwiftUI, written in " + (note("HackerZSwift") ?? "Swift")),
        ("Made with", "Blender for the models, Kokoro-82M for the voices"),
        ("Saved game", ("~/" + SaveFile().url.path.replacing(NSHomeDirectory() + "/", with: "")).replacing("/save.json", with: "")),
        ("Source", "github.com/HendrikReh/HackerZ"),
    ]

    /// What a bug report needs.
    private static var report: String {
        let machine = ProcessInfo.processInfo
        return [
            "HackerZ, \(version)",
            note("HackerZBuild").map { "Build: \($0)" },
            "System: \(system)",
            "Mac: \(chip), \(machine.processorCount) cores, \(machine.physicalMemory >> 30) GB memory",
            "Graphics: \(graphics)",
        ].compactMap(\.self).joined(separator: "\n")
    }

    private static var chip: String {
        var length = 0
        sysctlbyname("machdep.cpu.brand_string", nil, &length, nil, 0)
        var name = [UInt8](repeating: 0, count: length)
        sysctlbyname("machdep.cpu.brand_string", &name, &length, nil, 0)
        return String(decoding: name.prefix { $0 != 0 }, as: UTF8.self)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 22) {
            VStack(alignment: .leading, spacing: 4) {
                Text("HACKER\(Text("Z").foregroundStyle(Theme.cyan))").font(.system(size: 56, weight: .black, design: .monospaced)).kerning(-1)
                    .accessibilityLabel("HackerZ").accessibilityAddTraits(.isHeader)
                Text(Self.version).font(.system(size: 15, weight: .bold, design: .monospaced)).foregroundStyle(Theme.amber)
                Text("Break in. Copy one record. Get out. A hacking game for the Mac.").font(Theme.prose)
            }
            Grid(alignment: .leadingFirstTextBaseline, horizontalSpacing: 22, verticalSpacing: 6) {
                ForEach(Self.facts, id: \.0) { fact in
                    GridRow {
                        Text(fact.0).foregroundStyle(Theme.dim)
                        Text(fact.1).fontWeight(.semibold).textSelection(.enabled)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(Self.note("NSHumanReadableCopyright") ?? "© 2026 Hendrik Reh").font(Theme.body.weight(.bold))
                Text("Free for noncommercial use under the PolyForm Noncommercial License 1.0.0.")
                Text("Kokoro-82M is an open speech model, licensed under Apache 2.0.").foregroundStyle(Theme.dim)
            }
            .font(Theme.small)
            HStack(spacing: 10) {
                Button { dismiss() } label: { Text("Close").frame(minWidth: 110) }.buttonStyle(NeonButton(isLarge: true, isFilled: true)).keyboardShortcut(.defaultAction)
                Button(hasCopied ? "Copied" : "Copy for a Bug Report", action: copy).buttonStyle(NeonButton(color: Theme.dim, isLarge: true))
            }
        }
        .fixedSize()
        .padding(.horizontal, 44).padding(.vertical, 34)
        .background(Theme.background)
        .overlay { ConcentricRectangle().stroke(Theme.line, lineWidth: 2) }
        .foregroundStyle(Theme.text).font(Theme.body)
        .preferredColorScheme(.dark)
        // Esc closes it too. A button can only have one key.
        .background { Button("Close") { dismiss() }.keyboardShortcut(.cancelAction).opacity(0).accessibilityHidden(true) }
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(Self.report, forType: .string)
        hasCopied = true
    }
}
