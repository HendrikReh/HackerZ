import HackerZCore
import SwiftUI

/// Where programs are put together. Shows what the ICE already knows, right where you choose.
struct WorkbenchPanel: View {
    let session: Session
    @State private var payload = Payload.leech
    @State private var mask = Mask.drift
    @State private var delivery = Delivery.direct
    /// The program from the disk whose parts are shown above.
    @State private var editing: Int?

    var body: some View {
        Panel(title: "Workbench") {
            // In a small window the parts shrink, so that the deck stays in sight. A long deck scrolls.
            // Only the window decides that. What you have built must not move the buttons under the pointer.
            GeometryReader { space in
                let isTight = space.size.height < 700
                ViewThatFits(in: .vertical) {
                    bench(isTight: isTight)
                    bench(isTight: isTight, scrolls: true)
                }
            }
        }
        .frame(maxHeight: .infinity)
        // A new game counts its programs from 1 again.
        .onChange(of: session.state.deck.map(\.id)) { if edited == nil { editing = nil } }
        .onChange(of: session.wished, initial: true) {
            guard let wish = session.wished else { return }
            (payload, editing, session.wished) = (wish, nil, nil)
        }
    }

    private func bench(isTight: Bool, scrolls: Bool = false) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            parts(isTight: isTight)
            build
            Divider().overlay(Theme.line)
            deck(scrolls: scrolls)
            if hasMirror { badge }
        }
    }

    // MARK: Parts

    private func parts(isTight: Bool) -> some View {
        VStack(alignment: .leading, spacing: isTight ? 8 : 14) {
            row("What it does", payloads, $payload, isTight) { Part($0) }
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
                    .lit(session.isLit(.part(part(option))) && choice.wrappedValue != option)
                }
            }
            Text(part(choice.wrappedValue).explanation).font(Theme.small).fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: 30, alignment: .topLeading)
        }
    }

    /// Nobody needs a Surveyor before there is something to survey.
    private var payloads: [Payload] {
        Payload.allCases.filter { $0 != .surveyor || session.hasLeads || session.state.deck.contains { $0.payload == .surveyor } }
    }

    private var draft: Program { Program(id: 0, payload, mask, delivery) }

    /// Shows where the size comes from: "3 + 1 = 4".
    private var sum: String {
        let sizes = draft.parts.map(\.size).filter { $0 > 0 }
        return sizes.count > 1 ? sizes.map(String.init).joined(separator: " + ") + " = \(draft.size)" : "\(draft.size)"
    }

    private var edited: Program? { editing.flatMap(session.game.program) }

    private func edit(_ program: Program) {
        guard editing != program.id else { editing = nil; return }
        editing = program.id
        (payload, mask, delivery) = (program.payload, program.mask, program.delivery)
    }

    private var build: some View {
        let action = edited.map { Action.rebuild($0.id, payload, mask, delivery) } ?? .build(payload, mask, delivery)
        let objection = session.game.objection(to: action)
        let isUnchanged = edited.map { !$0.isGift && $0.parts == draft.parts } ?? false
        return HStack {
            VStack(alignment: .leading, spacing: 2) {
                // Always there, so that nothing jumps when a program is picked.
                Text(edited.map { "Changing \($0.name)" } ?? "New program").font(Theme.small).foregroundStyle(edited == nil ? Theme.dim : Theme.cyan)
                Text(draft.name).fontWeight(.bold)
                if isUnchanged {
                    Text("Pick other parts above.").font(Theme.small).foregroundStyle(Theme.dim)
                } else {
                    Text(objection ?? "Takes \(sum)\(edited == nil ? ", on disk and in memory" : "")").font(Theme.small).foregroundStyle(objection == nil ? Theme.dim : Theme.amber)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            Spacer()
            if edited != nil {
                Button("Cancel") { editing = nil }.buttonStyle(NeonButton(color: Theme.dim)).keyboardShortcut(.cancelAction)
            }
            Button(edited == nil ? "Build" : "Replace") {
                session.perform(action)
                editing = nil
            }
            .buttonStyle(NeonButton()).disabled(objection != nil)
            .lit(session.isLit(.build) && draft.parts.allSatisfy { session.isLit(.part($0)) })
        }
    }

    // MARK: Deck

    private func deck(scrolls: Bool) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(session.state.deck.isEmpty ? "Your disk" : session.controls.hints.fill("Your disk ({click} to change)")).font(Theme.small).foregroundStyle(Theme.dim)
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
            if scrolls { ScrollView { programs } } else { programs }
            if !session.state.deck.contains(where: { $0.payload == .leech }) {
                Label("No Leech. You can look around, but you can't take anything with you.", systemImage: "info.circle")
                    .font(Theme.small).foregroundStyle(Theme.amber).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var programs: some View {
        VStack(spacing: 1) {
            ForEach(session.state.deck) { program in
                HStack(spacing: 8) {
                    Button {
                        if let circuit = program.circuit { session.openWorkshop(.scope, circuit: circuit) }
                        else { edit(program) }
                    } label: {
                        HStack(spacing: 8) {
                            Image(systemName: Part(program.payload).symbol).frame(width: 18).foregroundStyle(Theme.cyan)
                            Text(program.name)
                            Spacer()
                            Text(program.isGift ? "takes no space" : "\(program.size)").font(Theme.small).foregroundStyle(program.isGift ? Theme.violet : Theme.dim)
                        }
                        .padding(.vertical, 3).padding(.horizontal, 4)
                        .background(editing == program.id ? Theme.cyan.opacity(0.16) : .clear)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("\(program.name), \(program.isGift ? "takes no space" : "size \(program.size)")")
                    .accessibilityHint("Shows its parts")
                    .accessibilityAddTraits(editing == program.id ? .isSelected : [])
                    Button { session.perform(.scrap(program.id)) } label: { Image(systemName: "xmark").frame(width: 20, height: 20).contentShape(Rectangle()) }
                        .buttonStyle(.plain).foregroundStyle(Theme.dim)
                        .accessibilityLabel("Remove \(program.name)").accessibilityIdentifier(Navigator.aside)
                }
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
        .accessibilityLabel("\(part.name), \(size), \(part.canBeLearned ? "ICE: " + level.label : "")")
        .accessibilityAddTraits(isChosen ? .isSelected : [])
        .help(part.explanation)
    }

    private var note: String { part.canBeLearned && level > .unknown ? level.label : size }
    /// Hiding and getting there come on top of what the program does.
    private var size: String { Payload(rawValue: part.rawValue) == nil ? "+\(part.size)" : "size \(part.size)" }
}
