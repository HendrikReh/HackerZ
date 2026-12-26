import HackerZCore
import SwiftUI

/// What the ICE of this city has seen of you, and what your machine can do. Both matter when you build.
struct LearnedPanel: View {
    let session: Session

    var body: some View {
        Panel(title: "What they know", accent: Theme.amber) {
            VStack(alignment: .leading, spacing: 6) {
                let known = Part.allCases.filter { $0.canBeLearned && session.state.familiarity($0) > .unknown }
                if known.isEmpty { Text("Nothing yet. Every part you use teaches them something.").foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true) }
                ForEach(known, id: \.self) { part in
                    let level = session.state.familiarity(part)
                    HStack {
                        Label(part.name, systemImage: part.symbol)
                        Spacer()
                        Text(level.label).foregroundStyle(level.color)
                    }
                }
                if !known.isEmpty { Text("They forget \(Balance.forgottenPerDay) uses of each part per day.").foregroundStyle(Theme.dim) }
            }
            .font(Theme.small)
        }
    }
}
