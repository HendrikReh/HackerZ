import HackerZContent
import HackerZCore
import SwiftUI

/// What is on the screen: the real game, or the practice job in front of it.
@Observable
final class Stage {
    let main: Session
    private(set) var practice: Session?
    @ObservationIgnored private let practiceJob: Scenario
    /// Nothing about the tutorial is saved, and one button is quickly pressed.
    var asksToLeave = false

    init(_ main: Session, practiceJob: Scenario) {
        self.main = main
        self.practiceJob = practiceJob
        main.controls.start(self)
    }

    var session: Session { practice ?? main }

    /// The real game waits behind the start screen, as it is.
    func startPractice() {
        Task {
            await main.finishMove()
            guard practice == nil else { return }
            main.standAside()
            let session = Session(practiceJob, options: main.options, beside: main)
            session.reduceMotion(main.scene.reducesMotion)
            practice = session
            await session.scene.build()
        }
    }

    func goToStart() {
        Task {
            await session.finishMove()
            practice = nil
            main.standAside()
        }
    }

    /// To the start screen, and from there back into the game.
    func toggleStart() {
        if practice != nil { asksToLeave = true } else if !main.isAtStart { goToStart() } else if main.hasGame { main.continueGame() }
    }

    /// From the tutorial into the real thing.
    func playForReal() {
        practice = nil
        main.sound.voice.hush()
        if hasOpenGame { main.continueGame() } else { main.newGame() }
    }

    var hasOpenGame: Bool { main.hasGame }

    /// A demo has nobody to ask.
    var asksBeforeClosing: Bool { main.options.demo == nil }

    /// What becomes of the game when it is closed now.
    var farewell: String {
        if let problem = main.saveProblem { return "\(problem)\nYour last moves will be lost." }
        let saved = switch main.state.phase {
        case _ where !main.hasGame: "There is no game in progress."
        case .run: "Your game is saved. You will be back inside, at \(main.name(main.state.run?.position ?? ""))."
        default: "Your game is saved."
        }
        return practice == nil ? saved : "The tutorial will start from the beginning next time. " + saved
    }

    func reduceMotion(_ isOn: Bool) {
        main.reduceMotion(isOn)
        practice?.reduceMotion(isOn)
    }
}
