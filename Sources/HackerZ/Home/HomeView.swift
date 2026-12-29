import HackerZContent
import HackerZCore
import SwiftUI

/// Home, and where everything starts. You sit at the desk and click what you want to use:
/// the left screen is the world, the right one is yourself, and the large one in the middle is the way in.
/// The room itself belongs to the 3D picture behind this, see `Flat`. Nothing here costs time, except sleeping.
struct HomeView: View {
    @Bindable var session: Session
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// What the pointer is on.
    @State private var touched: Flat.Spot?
    /// Should the picture ever fail, the game goes on without it.
    @State private var isImpatient = false

    private var flat: Flat { session.flat }
    private var isPractice: Bool { session.course != nil }
    private var isVisible: Bool { !session.scene.isCrossing && (flat.isInSight || isImpatient) }

    var body: some View {
        GeometryReader { space in
            // The room goes on behind the title bar, and what is written on things has to follow it.
            let top = space.safeAreaInsets.top, size = CGSize(width: space.size.width, height: space.size.height + top)
            let scale = Enlarged<EmptyView>.scale(in: size)
            // Next to the screen you are back in the room.
            Color.clear.contentShape(.rect).onTapGesture { flat.lean(to: .middle) }.accessibilityHidden(true)
            .frame(width: size.width, height: size.height)
            // Overlays, because things get larger than the window when you lean over, and must not push each other around.
            .overlay(alignment: .topLeading) { if flat.seat == .middle || !flat.isSettled { things(in: size, scale) } }
            .overlay(alignment: .topLeading) { if flat.seat != .middle, flat.isSettled { screen(in: size, scale) } }
            .overlay(alignment: .top) { Magnified.view(Self.zoom(scale)) { HomeBar(session: session) }.padding(.top, top) }
            .overlay { if flat.seat == .middle { middle(scale) } }
            .opacity(isVisible ? 1 : 0)
            .allowsHitTesting(isVisible)
            .animation(reduceMotion ? nil : .easeInOut(duration: 0.35), value: isVisible)
            .task {
                try? await Task.sleep(for: .seconds(4))
                isImpatient = true
            }
            .animation(reduceMotion ? nil : .easeOut(duration: 0.18), value: flat.isSettled)
            .onContinuousHover { phase in
                guard case .active(let place) = phase, size.width > 0, size.height > 0 else { return flat.look(at: .zero) }
                flat.look(at: [Float(place.x / size.width) * 2 - 1, 1 - Float(place.y / size.height) * 2])
            }
            .onChange(of: size, initial: true) {
                flat.header = top + 54 * Self.zoom(scale)
                session.scene.settle(in: size)
            }
            .onChange(of: session.scenario.id) { session.scene.settle(in: size) }
            .offset(y: -top)
        }
        .background { keys.disabled(!isVisible) }
        .confirmationDialog("Jack in without a single program?", isPresented: $session.asksToGoUnarmed) {
            Button("Jack In Anyway") { session.perform(.jackIn) }
            Button("Stay at the Desk", role: .cancel) {}.keyboardShortcut(.defaultAction)
        } message: {
            Text("You can walk, read and leave. You can't open locks, stop ICE or take anything with you. Build programs at the workbench on the right.")
        }
    }

    /// Left and right lean over, Esc sits back.
    private var keys: some View {
        Group {
            if flat.seat == .middle {
                Button("To the Left Screen") { session.open(session.leftTab) }.keyboardShortcut(.leftArrow, modifiers: [])
                Button("To the Right Screen") { session.open(session.rightTab) }.keyboardShortcut(.rightArrow, modifiers: [])
            } else {
                Button("Back to the Room") { flat.lean(to: .middle) }.keyboardShortcut(.cancelAction)
            }
        }
        .opacity(0).accessibilityHidden(true)
    }

    // MARK: The room

    private func things(in size: CGSize, _ scale: CGFloat) -> some View {
        ZStack(alignment: .topLeading) {
            board(.center, CGSize(width: 840, height: 525), in: size) { WayIn(session: session) }
            Group {
                board(.left, CGSize(width: 400, height: 250), in: size) { WorldScreen(session: session) }
                board(.right, CGSize(width: 400, height: 250), in: size) { DeckScreen(session: session) }
                board(.notebook, CGSize(width: 590, height: 400), in: size) { Notebook(session: session) }
                board(.deck, CGSize(width: 620, height: 176), in: size) { DeckPlate(game: session.game) }
            }
            .allowsHitTesting(false).accessibilityHidden(true)

            touch(.left, isPractice ? "Mail" : "Mail, Jobs and News", unread, in: size, scale) { session.open(session.leftTab) }
            touch(.right, isPractice ? "Workbench" : session.hasLeads ? "Programs and Cases" : "Programs", nil, in: size, scale) { session.open(isPractice ? .bench : session.rightTab) }
            if !isPractice {
                touch(.deckBody, "The Chandlery", nil, in: size, scale) { session.open(.shop) }
                touch(.lamp, "Sleep a Day", nil, in: size, scale) { session.sleep() }
                touch(.notebook, session.hasLeads ? "Case Book" : "Notes", nil, in: size, scale) { session.open(session.hasLeads ? .cases : .bench) }
            }
        }
        .opacity(flat.seat == .middle && flat.isSettled ? 1 : 0.75)
        .allowsHitTesting(flat.isSettled && !flat.isAsleep && !session.isPlayingOut)
    }

    private var unread: String? {
        let count = session.state.library.count { !session.state.read.contains($0) }
        return count > 0 ? "\(count) new" : nil
    }

    /// Writes something on a thing in the room, in the right perspective.
    @ViewBuilder private func board(_ spot: Flat.Spot, _ area: CGSize, in size: CGSize, @ViewBuilder _ content: () -> some View) -> some View {
        if let corners = flat.corners(of: spot, in: size), let way = ProjectionTransform(area, onto: corners) {
            content().frame(width: area.width, height: area.height).clipped()
                .opacity(flat.isAsleep ? 0.08 : 1).animation(.easeOut(duration: 0.5), value: flat.isAsleep)
                .projectionEffect(way)
        }
    }

    /// Something you can click, with its name below. What it does is in the name.
    @ViewBuilder private func touch(_ spot: Flat.Spot, _ name: String, _ news: String?, in size: CGSize, _ scale: CGFloat, action: @escaping () -> Void) -> some View {
        if let corners = flat.corners(of: spot, in: size) {
            let outline = Outline(corners: corners), box = outline.box, isTouched = touched == spot
            Button(action: action) {
                outline.shape
                    .stroke(Theme.cyan.opacity(isTouched ? 0.9 : 0), lineWidth: 1.5)
                    .shadow(color: Theme.cyan.opacity(isTouched ? 0.8 : 0), radius: 8)
                    .frame(width: box.width, height: box.height)
                    .contentShape(outline.shape)
            }
            .buttonStyle(.plain)
            .onHover { touched = $0 ? spot : touched == spot ? nil : touched }
            .overlay { if isLit(spot) { outline.shape.stroke(Theme.pink, lineWidth: 2.5).shadow(color: Theme.pink, radius: 6).allowsHitTesting(false) } }
            .accessibilityLabel(news.map { "\(name), \($0)" } ?? name)
            .offset(x: box.minX, y: box.minY)

            HStack(spacing: 7) {
                Text(name)
                if let news { Text(news).foregroundStyle(Theme.green) }
            }
            .font(.system(size: 11 * scale, weight: .medium, design: .monospaced))
            .foregroundStyle(isTouched ? Theme.cyan : Theme.text.opacity(0.85))
            .padding(.horizontal, 7 * scale).padding(.vertical, 3 * scale)
            .background(Theme.background.opacity(isTouched ? 0.92 : 0.62))
            .fixedSize()
            .position(x: box.midX, y: spot == .lamp ? box.minY - 12 * scale : box.maxY + 13 * scale)
            .opacity(flat.isAsleep ? 0 : 1)
            .allowsHitTesting(false).accessibilityHidden(true)
        }
    }

    /// In the tutorial: the thing on which the next step waits.
    private func isLit(_ spot: Flat.Spot) -> Bool {
        guard let lesson = session.course?.lesson else { return false }
        return lesson.spots.contains { place in
            guard session.isLit(place) else { return false }
            return switch place {
            case .document: spot == .left
            case .part, .build, .memories: spot == .right
            default: false
            }
        }
    }

    /// What lies in front of you: last night, the tutor, or the next step.
    @ViewBuilder private func middle(_ scale: CGFloat) -> some View {
        Group {
            if let payday = session.receipt {
                Magnified.view(scale) { ReceiptCard(session: session, payday: payday) }.frame(maxWidth: 460 * scale)
                    .shadow(color: .black.opacity(0.7), radius: 24)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else if isPractice {
                CoachCard(session: session, scale: scale).frame(maxWidth: 620 * scale)
                    .padding(.bottom, 14).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            } else if let errand = session.errands.first {
                NextStep(session: session, errand: errand, scale: scale)
                    .padding(.bottom, 16).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
            }
        }
        .opacity(flat.isAsleep ? 0 : 1)
        .animation(.easeOut(duration: 0.4), value: flat.isAsleep)
    }

    // MARK: Leaning over

    /// Half as much as elsewhere: here there is a lot to read, and room is worth something too.
    private static func zoom(_ scale: CGFloat) -> CGFloat { 1 + (scale - 1) * 0.5 }

    private func screen(in size: CGSize, _ scale: CGFloat) -> some View {
        let place = flat.frame(in: size), zoom = Self.zoom(scale)
        return Group {
            if flat.seat == .left { left(zoom) } else { right(zoom) }
        }
        .padding(14)
        .frame(width: place.width / zoom, height: place.height / zoom)
        .background(Theme.background.opacity(0.55).onTapGesture {})
        .scaleEffect(zoom, anchor: .topLeading)
        .frame(width: place.width, height: place.height, alignment: .topLeading)
        .offset(x: place.minX, y: place.minY)
        .transition(.opacity)
    }

    private func left(_ zoom: CGFloat) -> some View {
        VStack(spacing: 12) {
            if !isPractice {
                HStack(spacing: 6) {
                    tab(.files, "Mail and Papers", "doc.text")
                    tab(.jobs, "Jobs", "briefcase")
                    tab(.news, "City Wire", "newspaper")
                }
            }
            switch session.leftTab {
            case .jobs: JobsPanel(session: session)
            case .news: NewsPanel(session: session)
            default:
                HStack(alignment: .top, spacing: 12) {
                    FilesPanel(session: session).frame(width: 290)
                    ReaderPanel(session: session)
                }
            }
            if isPractice { CoachCard(session: session) }
        }
    }

    private func right(_ zoom: CGFloat) -> some View {
        VStack(spacing: 12) {
            if !isPractice {
                HStack(spacing: 6) {
                    tab(.bench, "Workbench", "hammer")
                    if session.hasLeads { tab(.cases, "Case Book", "magnifyingglass") }
                    tab(.shop, "The Chandlery", "cart")
                }
            }
            switch session.rightTab {
            case .cases: CasePanel(session: session)
            case .shop: ShopPanel(session: session)
            default:
                HStack(alignment: .top, spacing: 12) {
                    WorkbenchPanel(session: session)
                    VStack(spacing: 12) {
                        MemoriesPanel(session: session).lit(session.isLit(.memories))
                        if isPractice { CoachCard(session: session) } else { LearnedPanel(session: session) }
                    }
                    .frame(width: 430)
                    .frame(maxHeight: .infinity, alignment: .top)
                }
            }
        }
    }

    private func tab(_ tab: Session.DeskTab, _ name: String, _ symbol: String) -> some View {
        let isChosen = tab == (tab.seat == .left ? session.leftTab : session.rightTab)
        return Button { session.open(tab) } label: {
            Label(name, systemImage: symbol).font(Theme.heading).frame(maxWidth: .infinity).padding(.vertical, 8)
                .foregroundStyle(isChosen ? Theme.cyan : Theme.text)
                .background(isChosen ? Theme.cyan.opacity(0.16) : Theme.panel)
                .overlay { Rectangle().strokeBorder(isChosen ? Theme.cyan : Theme.line, lineWidth: 1) }
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(isChosen ? .isSelected : [])
    }
}

/// Four corners somewhere in the window, as a shape in its own frame.
private struct Outline {
    let box: CGRect
    let shape: Path

    init(corners: [CGPoint]) {
        let xs = corners.map(\.x), ys = corners.map(\.y)
        let box = CGRect(x: xs.min() ?? 0, y: ys.min() ?? 0, width: max(1, (xs.max() ?? 0) - (xs.min() ?? 0)), height: max(1, (ys.max() ?? 0) - (ys.min() ?? 0)))
        self.box = box
        shape = Path { path in
            path.addLines(corners.map { CGPoint(x: $0.x - box.minX, y: $0.y - box.minY) })
            path.closeSubpath()
        }
    }
}

/// The top of the window: who and when you are, and the way in from everywhere.
private struct HomeBar: View {
    let session: Session
    @Environment(Stage.self) private var stage
    private var isPractice: Bool { session.course != nil }

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 16) {
            Text("HACKER\(Text("Z").foregroundStyle(Theme.cyan))").font(.system(size: 22, weight: .black, design: .monospaced))
            Text(Session.label(session.state.version)).font(Theme.title).foregroundStyle(Theme.cyan).help("Your version. It goes up when you die.")
            Text("Day \(session.state.day), \(weekday)").foregroundStyle(Theme.dim).lineLimit(1)
            if !isPractice { purse }
            if let problem = session.saveProblem { Label(problem, systemImage: "exclamationmark.triangle").foregroundStyle(Theme.red) }
            Spacer()
            if session.flat.seat != .middle {
                Button("Back to the Room") { session.flat.lean(to: .middle) }.buttonStyle(NeonButton()).help("Esc")
                    .lit(needsOther)
            } else if !isPractice {
                Button("Workshop") { session.openWorkshop(.deck) }.buttonStyle(NeonButton()).keyboardShortcut("i", modifiers: .command)
                Button("Start Screen") { stage.goToStart() }.buttonStyle(NeonButton(color: Theme.dim)).help("Your game is saved.")
                Button("Sleep a Day") { session.sleep() }.buttonStyle(NeonButton())
                    .help("The ICE forgets \(Balance.forgottenPerDay) uses of every part, flagged badges work again, and there may be mail. But the clinic gets more guards as the days go by.")
            }
            SettingsButton { session.showsSettings = true }
            Button { session.jackIn() } label: { Label("Jack In", systemImage: "bolt.horizontal") }
                .buttonStyle(NeonButton(color: Theme.green))
                .keyboardShortcut(.return, modifiers: .command)
                .help("To \(session.scenario.target), ⌘↩")
                .accessibilityLabel("Jack In to \(session.scenario.target)")
                .lit(session.isLit(.jackIn))
                .disabled(isPractice && !session.isReadyToPractise)
        }
        .padding(.horizontal, 16).padding(.vertical, 10)
        .background(LinearGradient(colors: [Theme.background.opacity(0.9), Theme.background.opacity(0.55), .clear], startPoint: .top, endPoint: .bottom).padding(.bottom, -14).allowsHitTesting(false))
        .disabled(session.flat.isAsleep)
    }

    /// In the tutorial: whether the next step waits on the other screen.
    private var needsOther: Bool {
        guard let lesson = session.course?.lesson else { return false }
        return lesson.spots.contains { spot in
            guard session.isLit(spot) else { return false }
            return switch spot {
            case .document: session.flat.seat == .right
            case .part, .build, .memories: session.flat.seat == .left
            default: false
            }
        }
    }

    private var purse: some View {
        let career = session.state.career
        return HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(session.shownCredits.inCredits).font(Theme.title).foregroundStyle(Theme.amber).monospacedDigit()
            Text("\(career.rank.name), \(career.reputation) rep").foregroundStyle(Theme.violet)
        }
        .fixedSize()
        .help("What you own, and what they call you. " + (career.rank.next.map { "\($0.name) takes \($0.reputation) reputation." } ?? "Nobody is better known.")
              + " Reputation comes from jobs, from never being seen, and from places that are new to you.")
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(career.credits) credits, \(career.reputation) reputation, \(career.rank.name)")
    }

    private var weekday: String {
        ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday", "Sunday"][(session.state.day - 1) % 7]
    }
}

extension Session {
    /// Nobody goes in without what the lessons in there are about.
    var isReadyToPractise: Bool { game.isPackedForPractice && trouble == nil }

    /// What to do next, in a few words.
    func words(for errand: Errand) -> String {
        switch errand {
        case .read(let count): count == 1 ? "Read the new paper" : "Read \(count) new papers"
        case .choose: "Pick another job"
        case .build: "Build a program"
        case .pack(let payload): "Build a \(Part(payload).name)"
        case .replace(let count): count == 1 ? "Replace what they block" : "Replace \(count) blocked programs"
        case .fetch(let house): "Fetch your last body, \(house)"
        case .buy(let ware): "Buy a better \(ware.name.lowercased())"
        case .goIn: "Jack in to \(scenario.target)"
        }
    }

    /// And why.
    func reason(for errand: Errand) -> String {
        switch errand {
        case .read: "Many jobs are solved in the mail."
        case .choose: "You have got what you wanted at \(scenario.target)."
        case .build: "There is nothing on your disk."
        case .pack(.leech): "Without one you come home with nothing."
        case .pack(.surveyor): "It looks into a place before you do."
        case .pack: "You will miss it in there."
        case .replace: "The ICE knows every part of it. Use others, or sleep."
        case .fetch: "Your programs and a memory are still with it."
        case .buy: "You can afford it."
        case .goIn: "Nothing else has to be done first."
        }
    }
}

/// The one thing to do next, at the edge of the desk.
private struct NextStep: View {
    let session: Session
    let errand: Errand
    let scale: CGFloat

    var body: some View {
        Button { session.run(errand) } label: {
            HStack(spacing: 12 * scale) {
                Text("NEXT").font(.system(size: 10.5 * scale, weight: .bold, design: .monospaced)).kerning(2).foregroundStyle(Theme.dim)
                Text(session.words(for: errand)).font(.system(size: 13 * scale, weight: .semibold, design: .monospaced)).foregroundStyle(Theme.green)
                Text(session.reason(for: errand)).font(.system(size: 11.5 * scale, design: .monospaced)).foregroundStyle(Theme.dim)
            }
            .lineLimit(1)
            .padding(.horizontal, 14 * scale).padding(.vertical, 8 * scale)
            .background(Theme.panel.opacity(0.9))
            .overlay { Rectangle().strokeBorder(Theme.green.opacity(0.45), lineWidth: 1) }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(session.isPlayingOut)
        .accessibilityLabel("Next: \(session.words(for: errand)). \(session.reason(for: errand))")
    }
}
