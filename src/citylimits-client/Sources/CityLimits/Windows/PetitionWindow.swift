import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// One petition (`Interface/petition.uix`): who's asking, their plea, what it would do, and an answer
/// each way. What an advisor thinks of it opens over it (`Interface/opinion.uix`). It stays open
/// beside the map while the city runs and closes once it's answered, when they reply (`ReplyWindow`).
@MainActor
final class PetitionWindow {
    // Everything the two windows say, so nothing is laid out again until some of it changes.
    private struct Shown: Hashable {
        var wanted: String
        var petitioner: String
        var group: String?
        var plea: String
        var figures: Outcome
        var agree: AdvisorText
        var isStanding: Bool
    }
    // What an answer comes to, by the names the document has for it, and what a mod says of it.
    private struct Outcome: Hashable {
        static let names = ["does", "taxes", "nearby", "earns", "costs", "fee", "rating"]

        var about: String?
        var values: [String: String] = [:]
    }
    private struct Opinion: Hashable {
        var advisor: Int
        var role: String
        var words: String
    }

    let frame: WindowFrame
    let opinionFrame: WindowFrame
    let reply: ReplyWindow
    private let view = Interface.view("petition", fallbackSize: Vector2(x: 440, y: 240))
    private let opinionView = Interface.view("opinion", fallbackSize: Vector2(x: 400, y: 180))
    private let orders: CityOrders
    private let portraits: AdvisorPortraits
    private var petition: Petition?
    // The advisor whose opinion is shown, or was last.
    private var asked = 0
    private var shown: Shown?
    private var shownOpinion: Opinion?
    /// What the city calls its mayor, whom they speak to.
    var mayorTitle: () -> String = { "" }
    /// The petitions that wait for an answer.
    var petitions: () -> [Petition] = { [] }
    /// Told when the player takes a deal, for them to place its building.
    var onPlace: ((BuildingSpec) -> Void)?
    /// Told when an answer didn't go through.
    var onProblem: ((String) -> Void)?

    private var city: CitySimulation { orders.city }
    private var advisors: [AdvisorSpec] { city.definitions.advisors }

    init(orders: CityOrders, portraits: AdvisorPortraits) {
        (self.orders, self.portraits) = (orders, portraits)
        frame = Interface.frame(view)
        frame.showsMinimizeButton = true
        opinionFrame = Interface.frame(opinionView)
        reply = ReplyWindow(portraits: portraits)
        view.setHidden(advisors.isEmpty, named: "ask")
        opinionView.setHidden(advisors.count < 2, named: "next")
    }

    /// Opens it on a petition, in place of the one it had.
    func open(on petition: Petition, in windows: WindowManager) {
        if petition.id != self.petition?.id { windows.close(opinionFrame) }
        self.petition = petition
        refresh(in: windows)
        windows.open(frame) { [unowned self, unowned windows] event in
            if case .view(.pressed(control: let name)) = event { press(name, in: windows) }
            closeOrMinimize(event, frame, in: windows)
        }
    }

    /// Closes it if it's on the deal for a building, which has been placed.
    func placed(_ building: String?, in windows: WindowManager) {
        guard let petition, case .deal(let offered, _) = petition, offered.id == building else { return }
        windows.close(frame)
        hearReply(to: petition, agreed: true, in: windows)
    }

    private func press(_ name: String, in windows: WindowManager) {
        guard let petition else { return }
        switch name {
        case "agree":
            switch petition {
            case .ordinance(let ordinance): answer(.setOrdinance(ordinance.id, enacted: true), to: petition, agreed: true, in: windows)
            case .taxCut(let cut): answer(.cutTax(to: cut.to), to: petition, agreed: true, in: windows)
            case .deal(let building, _): onPlace?(building)
            }
        case "turnDown": answer(.declinePetition(petition.id), to: petition, agreed: false, in: windows)
        case "ask":
            asked = firstToAsk(about: petition)
            refreshOpinion()
            windows.open(opinionFrame, over: frame) { [unowned self, unowned windows] event in hear(event, in: windows) }
        default: break
        }
    }

    // In a region the host's word on it comes later, and by then the screen may be gone.
    private func answer(_ command: CityCommand, to petition: Petition, agreed: Bool, in windows: WindowManager) {
        windows.close(frame)
        orders.give(command) { [weak self, weak windows] result in
            guard let self, let windows, let result else { return }
            if case .refused(let reason) = result { onProblem?(reason.words) } else { hearReply(to: petition, agreed: agreed, in: windows) }
        }
    }

    private func hearReply(to petition: Petition, agreed: Bool, in windows: WindowManager) {
        reply.open(to: petition, agreed: agreed, in: city, mayor: mayorTitle(), on: windows)
    }

    private func hear(_ event: WindowFrame.Event, in windows: WindowManager) {
        switch event {
        case .closeRequested, .view(.pressed(control: "ok")): windows.close(opinionFrame)
        case .view(.pressed(control: "next")):
            asked = (asked + 1) % max(advisors.count, 1)
            refreshOpinion()
        default: break
        }
    }

    // Whoever looks after what the petition is about, or else the first of them.
    private func firstToAsk(about petition: Petition) -> Int {
        let topic = city.definitions.advisorTopics.first { $0.condition == petition.spec?.condition }
        return advisors.firstIndex { $0.id == topic?.advisor } ?? 0
    }

    /// Puts what they say in step with the city. Call each frame while it's open.
    func refresh(in windows: WindowManager) {
        guard let last = petition else { return }
        // One that isn't wanted any more stays to be read, with nothing left to answer.
        let standing = petitions().first { $0.id == last.id }
        let petition = standing ?? last
        self.petition = petition
        let told = gameText.words(for: petition, in: city, mayor: mayorTitle())
        let now = Shown(
            wanted: told.wanted, petitioner: told.petitioner, group: told.group, plea: told.plea, figures: figures(of: petition), agree: Self.agree(to: petition), isStanding: standing != nil)
        if now != shown {
            shown = now
            show(now, of: petition)
        }
        if windows.isOpen(opinionFrame) { refreshOpinion() }
    }

    private func figures(of petition: Petition) -> Outcome {
        var figures = Outcome()
        switch petition {
        case .ordinance(let ordinance):
            figures.about = ordinance.description
            figures.values["does"] = CityPanelWindow.list(ordinance.effects)
        case .taxCut(let cut):
            figures.values["does"] = CityPanelWindow.list(cut.effects)
            figures.values["taxes"] = gameText.taxes(of: cut)
        case .deal(let building, let deal):
            figures.values["nearby"] = gameText.nearby(building)
            figures.values["fee"] = Figures.money(deal.fee)
        }
        for name in ["does", "nearby"] { figures.values[name] = figures.values[name].map { $0.prefix(1).uppercased() + $0.dropFirst() } }
        figures.values[city.yearlyMoney(of: petition) > 0 ? "earns" : "costs"] = gameText.yearlyMoney(of: petition, in: city)
        figures.values["rating"] = city.ratingCost(of: petition).map {
            gameText.string($0.isForAccepting ? AdvisorText.ratingIfAccepted : .ratingIfRefused, DemandWindow.signed(-$0.points))
        }
        return figures
    }

    private static func agree(to petition: Petition) -> AdvisorText {
        switch petition {
        case .ordinance: .enact
        case .taxCut: .agree
        case .deal: .choosePlace
        }
    }

    private func show(_ now: Shown, of petition: Petition) {
        frame.title = now.wanted
        view.setText(now.petitioner, named: "name")
        view.setHidden(now.group == nil, named: "group")
        view.setText(now.group ?? "", named: "group")
        view.setText(now.plea, named: "plea")
        view.setText(now.figures.about ?? "", named: "about")
        view.setHidden(now.figures.about == nil, named: "about")
        for name in Outcome.names {
            view.setText(now.figures.values[name] ?? "", named: name)
            view.setHidden(now.figures.values[name] == nil, named: name + "Row")
        }
        view.setText(gameText.string(now.agree), named: "agree")
        for name in ["agree", "turnDown"] { view.setDisabled(!now.isStanding, named: name) }
        view.setImage(portraits.portrait(of: city.definitions.petitioner(for: petition)), named: "petitioner")
        view.fitSpeech(showsFigures: now.figures != Outcome())
    }

    private func refreshOpinion() {
        guard let petition, advisors.indices.contains(asked) else { return }
        let (advisor, mayor) = (advisors[asked], mayorTitle())
        let now = Opinion(
            advisor: asked, role: gameText.words(for: advisor, mayor: mayor, city: city.name).role,
            words: gameText.opinion(of: advisor, on: petition, in: city, mayor: mayor))
        guard now != shownOpinion else { return }
        shownOpinion = now
        opinionFrame.title = now.role
        opinionView.setText(advisor.name, named: "name")
        opinionView.setText(now.words, named: "words")
        opinionView.setImage(portraits.portrait(of: advisor), named: "advisor")
        opinionView.fitSpeech()
    }

    /// Draws the petition's window, with an edge around the portrait.
    func draw(in window: Rectangle) {
        frame.draw(in: window)
        view.outline("petitioner", in: window)
    }

    /// Draws the opinion's window, with an edge around the portrait.
    func drawOpinion(in window: Rectangle) {
        opinionFrame.draw(in: window)
        opinionView.outline("advisor", in: window)
    }
}
