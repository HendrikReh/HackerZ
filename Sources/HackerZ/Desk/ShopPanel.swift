import HackerZCore
import SwiftUI

/// The Chandlery. Says what a thing costs, and what is left after that.
struct ShopPanel: View {
    let session: Session

    var body: some View {
        Panel(title: "The Chandlery", accent: Theme.amber) {
            ScrollView {
                VStack(alignment: .leading, spacing: 9) {
                    Text("Faster and more at once, never quieter. The machine stays yours when you die. Programs don't.")
                        .font(Theme.small).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
                    Columns {
                        heading("Hardware")
                        ForEach(Ware.hardware) { WareRow(session: session, ware: $0) }
                        graphics
                    } second: {
                        heading("Programs that take no disk space")
                        ForEach(Ware.programs) { WareRow(session: session, ware: $0) }
                    }
                }
            }
        }
        .frame(maxHeight: .infinity)
    }

    private func heading(_ text: String) -> some View {
        Text(text).font(Theme.heading).foregroundStyle(Theme.amber).padding(.top, 4).accessibilityAddTraits(.isHeader)
    }

    /// Selling it now would only take somebody's money.
    private var graphics: some View {
        ShopRow(symbol: "square.grid.3x3", name: "Graphics", size: "none", note: "Runs AI programs. There are none yet, so Osk doesn't stock it.", isDim: true) {
            Text("not in stock").font(Theme.small).foregroundStyle(Theme.dim)
        }
    }
}

private struct WareRow: View {
    let session: Session
    let ware: Ware

    var body: some View {
        let offer = session.game.offer(ware), objection = session.game.objection(to: .buy(ware))
        ShopRow(symbol: ware.symbol, name: ware.name, size: size(offer), note: ware.pitch, isDim: offer == nil) {
            if let offer {
                VStack(alignment: .trailing, spacing: 3) {
                    Button(offer.price.inCredits) { session.perform(.buy(ware)) }
                        .buttonStyle(NeonButton(color: Theme.amber)).disabled(objection != nil)
                        .accessibilityLabel("Buy \(ware.name) for \(offer.price) credits")
                    Text(consequence(offer)).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(Theme.dim)
                }
            } else {
                Text(ware.program == nil ? "the best there is" : "yours").font(Theme.small).foregroundStyle(Theme.green)
            }
        }
    }

    private func size(_ offer: Offer?) -> String {
        guard ware.program == nil else { return "\(ware.program?.footprint ?? 0) memory" }
        if let offer { return "\(offer.from) → \(offer.to)" }
        return switch ware {
        case .disk: "\(session.state.hardware.disk)"
        case .cores: "\(session.state.hardware.cores) cores"
        default: "\(session.state.hardware.memory)"
        }
    }

    /// What you would have left, or what is missing.
    private func consequence(_ offer: Offer) -> String {
        let career = session.state.career, left = career.credits - offer.price
        if career.rank < offer.rank { return "takes \(offer.rank.reputation) reputation" }
        return left < 0 ? "\((-left).inCredits) short" : "leaves \(left.inCredits)"
    }
}

private struct ShopRow<Price: View>: View {
    let symbol: String
    let name: String
    let size: String
    let note: String
    let isDim: Bool
    @ViewBuilder let price: Price

    var body: some View {
        HStack(alignment: .center, spacing: 12) {
            Image(systemName: symbol).font(.system(size: 17)).frame(width: 26).foregroundStyle(isDim ? Theme.dim : Theme.cyan)
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(name).fontWeight(.bold)
                    Text(size).font(Theme.small).foregroundStyle(isDim ? Theme.dim : Theme.cyan)
                }
                Text(note).font(Theme.small).foregroundStyle(Theme.dim).fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 8)
            price.fixedSize()
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(Theme.background.opacity(0.55))
        .overlay { Rectangle().strokeBorder(Theme.line.opacity(0.7), lineWidth: 1) }
        .opacity(isDim ? 0.75 : 1)
        .accessibilityElement(children: .contain)
    }
}
