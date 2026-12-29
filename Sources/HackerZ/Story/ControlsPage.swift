import HackerZControls
import SwiftUI

/// Which key, mouse button and controller button means what, and how to change it. Part of the settings.
struct ControlsPage: View {
    let controls: Controls
    @State private var asksToReset = false

    private static let widths: (name: CGFloat, keyboard: CGFloat, mouse: CGFloat, pad: CGFloat) = (252, 180, 152, 216)
    private var kind: PadKind { controls.pad?.kind ?? .playStation }

    var body: some View {
        let clashes = controls.bindings.conflicts
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: "gamecontroller").foregroundStyle(controls.pad == nil ? Theme.dim : Theme.green)
                Text(controls.pad.map { "\($0.name) is connected." } ?? "No controller. Pair one in System Settings under Bluetooth, and it works at once.").foregroundStyle(controls.pad == nil ? Theme.dim : Theme.text)
            }
            .font(Theme.small)
            VStack(spacing: 0) {
                HStack(spacing: 0) {
                    Text("").frame(width: Self.widths.name, alignment: .leading)
                    ForEach(Device.allCases, id: \.self) { Text($0.name).frame(width: width(of: $0), alignment: .leading) }
                    Spacer(minLength: 0)
                }
                .font(Theme.heading).foregroundStyle(Theme.cyan).padding(.horizontal, 12).padding(.vertical, 8)
                .background(Theme.panel)
                Rectangle().fill(Theme.line).frame(height: 1)
                ScrollView {
                    VStack(alignment: .leading, spacing: 0) {
                        ForEach(Command.Group.allCases, id: \.self) { group in
                            Text(group.name.uppercased()).font(Theme.heading).kerning(1.2).foregroundStyle(Theme.dim).padding(.horizontal, 12).padding(.top, 14).padding(.bottom, 4)
                                .accessibilityAddTraits(.isHeader)
                            ForEach(group.commands, id: \.self) { row($0, clashes) }
                        }
                    }
                    .padding(.bottom, 10)
                }
                .frame(height: 372)
            }
            .background(Theme.panel.opacity(0.6))
            .overlay { Rectangle().strokeBorder(Theme.line, lineWidth: 1) }
            HStack(alignment: .top, spacing: 14) {
                Text(message(clashes)).foregroundStyle(controls.capture == nil && (!clashes.isEmpty || controls.refusal != nil) ? Theme.amber : controls.capture == nil ? Theme.dim : Theme.cyan)
                    .font(Theme.small).lineLimit(3, reservesSpace: true).frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityAddTraits(.updatesFrequently)
                Button("Reset All") { asksToReset = true }.buttonStyle(NeonButton(color: Theme.dim)).disabled(controls.bindings == .standard)
            }
        }
        .confirmationDialog("Reset all controls?", isPresented: $asksToReset) {
            Button("Reset") { controls.reset() }
            Button("Cancel", role: .cancel) {}
        } message: { Text("Keyboard, mouse and controller go back to how they came.") }
        .onDisappear { controls.listen(nil) }
    }

    /// What is going on, or what is wrong, or how this works.
    private func message(_ clashes: [Bindings.Conflict]) -> String {
        if let capture = controls.capture {
            let what = capture.device == .pad ? (controls.pad == nil ? "Connect a controller and press the button" : "Press the button") : "Press the key"
            return "\(what) for \"\(capture.command.name)\". Esc keeps things as they are" + (capture.old == nil ? "." : ", ⌫ takes it away.")
        }
        if let refusal = controls.refusal { return refusal }
        if let clash = clashes.first {
            let names = clash.commands.map { "\"\($0.name)\"" }.formatted(.list(type: .and).locale(Locale(identifier: "en_US")))
            return "\(clash.input.label(kind)) is on \(names). Only one of them will answer." + (clashes.count > 1 ? " \(clashes.count - 1) more like this." : "")
        }
        return controls.hints.fill("{click} a key or a button to change it, + adds a second one.") + " A plain click always means what the pointer is on, and pinching always zooms."
    }

    private func width(of device: Device) -> CGFloat {
        switch device {
        case .keyboard: Self.widths.keyboard
        case .mouse: Self.widths.mouse
        case .pad: Self.widths.pad
        }
    }

    private func row(_ command: Command, _ clashes: [Bindings.Conflict]) -> some View {
        HStack(spacing: 0) {
            Text(command.name).frame(width: Self.widths.name, alignment: .leading)
            ForEach(Device.allCases, id: \.self) { device in
                HStack(spacing: 5) {
                    let inputs = controls.bindings.inputs(command, device)
                    if device == .mouse { mouse(command, inputs, clashes) } else if command != .look {
                        ForEach(inputs, id: \.self) { input in
                            chip(command, device, input, isClash: clashes.contains { $0.input == input && $0.commands.contains(command) })
                        }
                        if inputs.count < Bindings.most { chip(command, device, nil) }
                    }
                }
                .frame(width: width(of: device), alignment: .leading)
            }
            Spacer(minLength: 0)
            if !controls.bindings.isStandard(command) {
                Button { controls.reset(command) } label: { Image(systemName: "arrow.uturn.backward") }
                    .buttonStyle(Chip(color: Theme.dim)).help("Back to how it came").accessibilityLabel("Reset \(command.name)")
            }
        }
        .font(Theme.small)
        .padding(.leading, 12).padding(.trailing, 10).padding(.vertical, 3)
    }

    /// One key or button. Without one, it adds one.
    private func chip(_ command: Command, _ device: Device, _ input: Input?, isClash: Bool = false) -> some View {
        let capture = Controls.Capture(command: command, device: device, old: input), isListening = controls.capture == capture
        return Button(isListening ? "…" : input?.label(kind) ?? "+") { controls.listen(isListening ? nil : capture) }
            .buttonStyle(Chip(color: isClash ? Theme.amber : input == nil ? Theme.dim : Theme.text, isChosen: isListening, isFaint: input == nil && !isListening))
            .contextMenu { if let input { Button("Remove") { controls.remove(input, from: command) } } }
            .accessibilityLabel("\(command.name), \(device.name), \(input?.label(kind) ?? "add")")
    }

    /// There are only a few, so one picks from a list.
    @ViewBuilder private func mouse(_ command: Command, _ inputs: [Input], _ clashes: [Bindings.Conflict]) -> some View {
        let choices = MouseInput.allCases.map(Input.mouse).filter(command.accepts)
        if command == .go || command == .press { Text("Click").foregroundStyle(Theme.dim).padding(.trailing, 3) }
        ForEach(inputs, id: \.self) { input in
            Menu(input.label()) {
                choose(from: choices, instead: input, inputs, command)
                Divider()
                Button("Remove") { controls.remove(input, from: command) }
            }
            .menuStyle(.button).buttonStyle(Chip(color: clashes.contains { $0.input == input && $0.commands.contains(command) } ? Theme.amber : Theme.text)).menuIndicator(.hidden).fixedSize()
            .accessibilityLabel("\(command.name), Mouse, \(input.label())")
        }
        if inputs.count < (command == .look ? 1 : Bindings.most) {
            Menu("+") { choose(from: choices, instead: nil, inputs, command) }
                .menuStyle(.button).buttonStyle(Chip(color: Theme.dim, isFaint: true)).menuIndicator(.hidden).fixedSize()
                .accessibilityLabel("\(command.name), Mouse, add")
        }
    }

    private func choose(from choices: [Input], instead old: Input?, _ inputs: [Input], _ command: Command) -> some View {
        ForEach(choices.filter { $0 == old || !inputs.contains($0) }, id: \.self) { choice in Button(choice.label()) { controls.replace(old, with: choice, for: command) } }
    }
}

/// Small, because there are many of them.
private struct Chip: ButtonStyle {
    let color: Color
    var isChosen = false
    var isFaint = false

    func makeBody(configuration: Configuration) -> some View {
        let isSolid = isChosen || configuration.isPressed
        configuration.label.font(Theme.small.weight(isFaint ? .regular : .semibold)).lineLimit(1).fixedSize()
            .foregroundStyle(isSolid ? Theme.background : color)
            .padding(.horizontal, 8).padding(.vertical, 3).frame(minWidth: 26)
            .background(isSolid ? Theme.cyan : Theme.background.opacity(isFaint ? 0.2 : 0.7))
            .overlay { Rectangle().strokeBorder(color == Theme.amber ? color : Theme.line.opacity(isFaint ? 0.5 : 1), lineWidth: 1) }
            .contentShape(Rectangle())
    }
}
