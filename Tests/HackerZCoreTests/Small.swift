import Foundation
@testable import HackerZCore

/// door - hall - safe, with a side room off the hall. Sentry and black ICE only when asked for.
/// `more` adds to the contract itself, like terms and loot.
func small(ice: String = "", documents: [Scenario.Document] = [note, record], memories: Bool = false, more: String = "", hasStaff: Bool = true) -> Scenario {
    let memory = { (id: String, perk: String) in
        #"{"id":"\#(id)","title":"t","text":"t","perk":"\#(perk)","effect":"e"}"#
    }
    let staff = #"{"id":"good","name":"G","role":"","holds":true,"knownFrom":"note"},{"id":"bad","name":"B","role":"","holds":false,"knownFrom":"note"}"#
    let kept = memories ? [memory("a", "deckSpace"), memory("b", "nimble")].joined(separator: ",") : ""
    let json = """
    {\(more)"title":"t","target":"t","start":"door","recordNode":"safe","recordDocument":"record",
     "nodes":[
      {"id":"door","name":"Door","model":"gate","position":[0,0,0],"exitClosesAfter":5,"blurb":""},
      {"id":"hall","name":"Hall","model":"hub","position":[1,0,0],"blurb":""},
      {"id":"side","name":"Side","model":"data","position":[1,0,1],"blurb":""},
      {"id":"safe","name":"Safe","model":"vault","position":[2,0,0],"lock":2,"staff":false,"blurb":""}],
     "edges":[{"a":"door","b":"hall"},{"a":"hall","b":"side"},{"a":"hall","b":"safe"},{"a":"safe","b":"door","oneWay":true}],
     "ice":[\(ice)],
     "vault":{"node":"safe","words":[{"weekdays":[1,2,3,4,5,6,7],"text":"WORD"}],
              "numbers":[{"fromDay":1,"text":"1"},{"fromDay":3,"text":"2"}]},
     "identities":[\(hasStaff ? staff : "")],
     "memories":[\(kept)],"relics":[],"news":[{"day":1,"text":"n"}],
     "endings":[{"id":"x","choice":"","hint":"","title":"","text":"","headlines":[]},
                {"id":"y","choice":"","hint":"","title":"","text":"","headlines":[]}]}
    """
    var scenario = try! JSONDecoder().decode(Scenario.self, from: Data(json.utf8))
    scenario.documents = documents
    return scenario
}

let note = Scenario.Document(id: "note", title: "n", sender: "s", place: "side", fromDay: 1, untilDay: nil, body: "b")
let record = Scenario.Document(id: "record", title: "r", sender: "s", place: "safe", fromDay: 1, untilDay: nil, body: "b")

/// Stays in the side room.
let sentry = #"{"id":"guard","name":"G","kind":"sentry","loop":["side"]}"#
let black = #"{"id":"black","name":"B","kind":"black","loop":["safe"]}"#

/// Something that sells, in the side room.
let loot = #""loot":[{"id":"gem","node":"side","name":"g","worth":50}],"#

/// The same place as a small job, with its own mail.
func errand(_ id: String = "errand", ice: String = "", needs: Int = 0, more: String = "") -> Scenario {
    let terms = #""id":"\#(id)","terms":{"credits":100,"reputation":10,"needs":\#(needs),"aftermath":"a"},"loot":[{"id":"\#(id)-gem","node":"side","name":"g","worth":50}],"#
    func text(_ name: String, _ place: String) -> Scenario.Document { .init(id: id + name, title: "t", sender: "s", place: place, fromDay: 1, untilDay: nil, body: "b") }
    return small(ice: ice, documents: [text("-mail", "inbox"), record], more: terms + more, hasStaff: false)
}

/// A game that is already inside, with these programs in the deck, numbered from 1.
func inside(_ scenario: Scenario, jobs: [Scenario] = [], job: String? = nil, _ programs: [(Payload, Mask, Delivery)] = []) -> Game {
    var game = Game(scenario, jobs: jobs, seed: 1)
    if let job { game.apply(.choose(job)) }
    for (payload, mask, delivery) in programs { game.apply(.build(payload, mask, delivery)) }
    game.apply(.jackIn)
    return game
}

extension [Event] {
    var refused: Bool { contains { if case .refused = $0 { true } else { false } } }
}

extension Game {
    @discardableResult
    mutating func wait(for ticks: Int) -> [Event] { (0..<ticks).flatMap { _ in apply(.wait) } }

    /// Waits until nothing runs any more.
    @discardableResult
    mutating func finish() -> [Event] {
        var events: [Event] = []
        for _ in 0..<60 where state.run?.running.isEmpty == false { events += apply(.wait) }
        return events
    }
}
