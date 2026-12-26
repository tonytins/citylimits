import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// One of the city's advisors (`Interface/advisor.uix`), and their advice: on what's in the headline
/// the player followed, or else on the first of their topics there's something to say about. With
/// nothing to say, they introduce themselves, or now and then say something in passing. It stays open beside the map while the city runs, and
/// minimizes.
@MainActor
final class AdvisorWindow {
    // Everything the window says, so nothing is laid out again until some of it changes.
    private struct Shown: Hashable {
        var advisor: String
        var role: String
        var headline: String?
        var words: String
    }

    private struct OpinionMoment: Equatable {
        var date: GameDate
        var rating: MayorRating
    }

    let frame: WindowFrame
    private let view = Interface.view("advisor", fallbackSize: Vector2(x: 440, y: 240))
    private let orders: CityOrders
    private let portraits: AdvisorPortraits
    private var advisor: AdvisorSpec?
    // What they're advising on, by its topic's id, for as long as it holds.
    private var openTopic: String?
    private var shown: Shown?
    // How many visits there are to each one that finds an advisor with something to say in passing.
    private static let visitsPerAside = 6
    // Who has introduced themselves, which comes before anything in passing.
    private var introduced: Set<String> = []
    // What they say in passing on this visit, and what was said last.
    private var aside: String?
    private var lastAside: String?
    // What residents thought of the mayor, and when, as asking takes some counting on the map.
    private var opinion: (at: OpinionMoment, MayorOpinion)?
    /// What the city calls its mayor, whom they speak to.
    var mayorTitle: () -> String = { "" }
    /// What all the advisors have to say of the city now.
    var topics: () -> [AdvisorTopic] = { [] }

    private var city: CitySimulation { orders.city }

    init(orders: CityOrders, portraits: AdvisorPortraits) {
        (self.orders, self.portraits) = (orders, portraits)
        frame = Interface.frame(view)
        frame.showsMinimizeButton = true
    }

    /// Opens it on an advisor, in place of the one it had.
    func open(_ advisor: AdvisorSpec, in windows: WindowManager) { open(advisor, topic: nil, in: windows) }

    /// Opens it on what an advisor has to say of a topic. When that's no longer so, they're there
    /// with whatever else they have.
    func open(on topic: AdvisorTopic, in windows: WindowManager) {
        guard let advisor = city.definitions.advisors.first(where: { $0.id == topic.advisor }) else { return }
        open(advisor, topic: topic.id, in: windows)
    }

    private func open(_ advisor: AdvisorSpec, topic: String?, in windows: WindowManager) {
        (self.advisor, openTopic, opinion, aside) = (advisor, topic, nil, pickAside(of: advisor))
        refresh()
        windows.open(frame) { [unowned self, unowned windows] event in
            if case .view(.pressed(control: "ok")) = event { windows.close(frame) } else { closeOrMinimize(event, frame, in: windows) }
        }
    }

    // It's only for show, so it needn't come out the same twice.
    private func pickAside(of advisor: AdvisorSpec) -> String? {
        guard !topics().contains(where: { $0.advisor == advisor.id }), !introduced.insert(advisor.id).inserted else { return nil }
        guard Int.random(in: 0..<Self.visitsPerAside) == 0 else { return nil }
        let picked = gameText.asides(of: advisor, mayor: mayorTitle(), city: city.name).filter { $0 != lastAside }.randomElement()
        lastAside = picked ?? lastAside
        return picked
    }

    /// Puts what they say in step with the city. Call each frame while it's open.
    func refresh() {
        guard let advisor else { return }
        let mayor = mayorTitle()
        let theirs = topics().filter { $0.advisor == advisor.id }
        // Advice being read stays while it holds, whatever else comes up.
        let topic = theirs.first { $0.id == openTopic } ?? theirs.first
        openTopic = topic?.id
        let words = gameText.words(for: advisor, mayor: mayor, city: city.name)
        // Every topic has words: the game's, or its mod's.
        let advice = topic.flatMap { gameText.advice(on: $0, in: city, mayor: mayor, opinion: currentOpinion) }
        let passing = city.disastersUnderWay.isEmpty ? aside : nil
        let now = Shown(advisor: advisor.id, role: words.role, headline: advice?.headline, words: advice?.advice ?? passing ?? words.introduction)
        guard now != shown else { return }
        shown = now
        frame.title = now.role
        view.setImage(portraits.portrait(of: advisor), named: "portrait")
        view.setText(advisor.name, named: "name")
        view.setHidden(now.headline == nil, named: "headline")
        view.setText(now.headline ?? "", named: "headline")
        view.setText(now.words, named: "words")
        view.fitSpeech()
    }

    private func currentOpinion() -> MayorOpinion {
        let now = OpinionMoment(date: city.date, rating: city.rating)
        if let opinion, opinion.at == now { return opinion.1 }
        let asked = city.mayorOpinion()
        opinion = (now, asked)
        return asked
    }

    /// Draws the window, with an edge around the portrait.
    func draw(in window: Rectangle) {
        frame.draw(in: window)
        view.outline("portrait", in: window)
    }
}
