import HackerZCore
import SwiftUI

/// Where programs are put together. Shows what the ICE already knows, right where you choose.
struct WorkbenchPanel: View {
    let session: Session
    @State private var payload = Payload.leech
    @State private var mask = Mask.drift
    @State private var delivery = Delivery.direct

    var body: some View {
        Panel(title: "Workbench") {
            VStack(alignment: .leading, spacing: 14) {
                // In a small window the parts shrink, so that the deck always stays in sight.
                ViewThatFits(in: .vertical) {
                    parts(isTight: false)
                    parts(isTight: true)
                    ScrollView { parts(isTight: true) }
                }
                build
                Divider().overlay(Theme.line)
                deck
                if hasMirror { badge }
            }
            .frame(maxHeight: .infinity, alignment: .top)
        }
        .frame(maxHeight: .infinity)
    }

    // MARK: Parts

    private func parts(isTight: Bool) -> some View {
        VStack(alignment: .leading, spacing: isTight ? 8 : 14) {
            row("What it does", Payload.allCases, $payload, isTight) { Part($0) }
            row("How it hides", Mask.allCases, $mask, isTight) { Part($0) }
            row("How it gets there", Delivery.allCases, $delivery, isTight) { Part($0) }
        }
    }

    private func row<P: Hashable>(_ title: String, _ all: [P], _ choice: Binding<P>, _ isTight: Bool, part: @escaping (P) -> Part) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(Theme.small).foregroundStyle(Theme.dim)
            HStack(spacing: 6) {
                ForEach(all, id: \.self) { option in
                    PartButton(part: part(option), level: session.state.familiarity(part(option)), isChosen: choice.wrappedValue == option, isTight: isTight) {
                        choice.wrappedValue = option
                    }
                }
            }
            Text(part(choice.wrappedValue).explanation).font(Theme.small).fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: isTight ? 0 : 30, alignment: .topLeading)
        }
    }

    private var draft: Program { Program(id: 0, payload, mask, delivery) }

    private var build: some View {
        let action = Action.build(payload, mask, delivery)
        let objection = session.game.objection(to: action)
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(draft.name).fontWeight(.bold)
                Text(objection ?? "Size \(draft.size), on disk and in memory").font(Theme.small).foregroundStyle(objection == nil ? Theme.dim : Theme.amber)
            }
            Spacer()
            Button("Build") { session.perform(action) }.buttonStyle(NeonButton()).disabled(objection != nil)
        }
    }

    // MARK: Deck

    private var deck: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Your disk").font(Theme.small).foregroundStyle(Theme.dim)
                Spacer()
                Text("\(session.game.diskUsed) of \(session.game.disk) used").font(Theme.small).foregroundStyle(Theme.dim)
            }
            HStack(spacing: 3) {
                ForEach(0..<session.game.disk, id: \.self) { slot in
                    Rectangle().fill(slot < session.game.diskUsed ? Theme.cyan : Theme.line.opacity(0.5)).frame(height: 7)
                }
            }
            .accessibilityHidden(true)
            Text(machine).font(Theme.small).foregroundStyle(Theme.dim)
                .help("The CPU does the work, one unit per core and tick. Memory limits what runs at the same time.")
            if session.state.deck.isEmpty {
                Text("Empty. Whatever you had died with you, or was never built.").font(Theme.small).foregroundStyle(Theme.dim)
            }
            ForEach(session.state.deck) { program in
                HStack(spacing: 8) {
                    Image(systemName: Part(program.payload).symbol).frame(width: 18).foregroundStyle(Theme.cyan)
                    Text(program.name)
                    Spacer()
                    Text(program.isGift ? "takes no space" : "\(program.size)").font(Theme.small).foregroundStyle(program.isGift ? Theme.violet : Theme.dim)
                    Button { session.perform(.scrap(program.id)) } label: { Image(systemName: "xmark").frame(width: 20, height: 20).contentShape(Rectangle()) }
                        .buttonStyle(.plain).foregroundStyle(Theme.dim)
                        .accessibilityLabel("Remove \(program.name)")
                }
            }
            if !session.state.deck.contains(where: { $0.payload == .leech }) {
                Label("No Leech. You can look around, but you can't take the record.", systemImage: "info.circle")
                    .font(Theme.small).foregroundStyle(Theme.amber).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var machine: String {
        let hardware = session.state.hardware
        func cores(_ count: Int) -> String { count == 0 ? "none" : count == 1 ? "1 core" : "\(count) cores" }
        return "CPU \(cores(hardware.cores))   GPU \(cores(hardware.gpu))   Memory \(hardware.memory)"
    }

    private var hasMirror: Bool { mask == .mirror || session.state.deck.contains { $0.mask == .mirror } }

    private var badge: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("Whose badge do your Mirrors show?").font(Theme.small).foregroundStyle(Theme.dim)
            if session.game.knownIdentities.isEmpty {
                Text("You don't know anybody who works there.").font(Theme.small).foregroundStyle(Theme.amber)
            } else {
                Picker("Badge", selection: Binding(get: { session.state.badge }, set: { session.perform(.wear($0)) })) {
                    Text("Nobody").tag(String?.none)
                    ForEach(session.game.knownIdentities) { Text("\($0.name), \($0.role)").tag(Optional($0.id)) }
                }
                .labelsHidden()
            }
        }
    }
}

private struct PartButton: View {
    let part: Part
    let level: Familiarity
    let isChosen: Bool
    let isTight: Bool
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 4) {
                if !isTight { Image(systemName: part.symbol).font(.system(size: 16)).frame(height: 20) }
                Text(part.name).font(Theme.heading)
                Text(note).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(part.canBeLearned ? level.color : Theme.dim)
                    .lineLimit(1).minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity).padding(.vertical, isTight ? 5 : 8)
            .foregroundStyle(isChosen ? Theme.cyan : Theme.text)
            .background(isChosen ? Theme.cyan.opacity(0.16) : Theme.background.opacity(0.6))
            .overlay { Rectangle().strokeBorder(isChosen ? Theme.cyan : Theme.line, lineWidth: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("\(part.name), size \(part.size), \(part.canBeLearned ? "ICE: " + level.label : "")")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .help(part.explanation)
    }

    private var note: String { part.canBeLearned && level > .unknown ? level.label : "size \(part.size)" }
}
