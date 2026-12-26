import CityLimitsCore
import CityLimitsText
import Hudini
import Raylib

/// What the advisor who looks after the city's loans makes of one before it's taken
/// (`Interface/loan.uix`), over the budget, which holds the city still while it's read.
@MainActor
final class LoanWindow {
    let frame: WindowFrame
    private let view = Interface.view("loan", fallbackSize: Vector2(x: 440, y: 260))
    private let city: CitySimulation
    private let portraits: AdvisorPortraits
    /// What the city calls its mayor, whom they speak to.
    var mayorTitle: () -> String = { "" }

    init(city: CitySimulation, portraits: AdvisorPortraits) {
        (self.city, self.portraits) = (city, portraits)
        frame = Interface.frame(view)
    }

    /// Opens it on a loan, over `parent`, and does `borrow` if the player goes on. `backsUp` is
    /// whether the city can be backed up, which it is before its first loan.
    func open(on lender: LenderSpec, backsUp: Bool, over parent: WindowFrame, in windows: WindowManager, borrow: @escaping () -> Void) {
        let topic = city.definitions.advisorTopics.first { $0.condition == .loanTrouble }
        guard let advisor = city.definitions.advisors.first(where: { $0.id == topic?.advisor }) ?? city.definitions.advisors.first else { return borrow() }
        let mayor = mayorTitle()
        let told = gameText.words(onBorrowingFrom: lender, in: city, mayor: mayor)
        frame.title = gameText.words(for: advisor, mayor: mayor, city: city.name).role
        view.setImage(portraits.portrait(of: advisor), named: "portrait")
        view.setText(advisor.name, named: "name")
        view.setText(told.headline, named: "headline")
        view.setText(told.advice, named: "words")
        view.setText(gameText.string(backsUp ? AdvisorText.backsUp : .noBackup), named: "backup")
        view.setHidden(!city.budget.loans.isEmpty, named: "backup")
        view.setText(Figures.money(lender.payBack), named: "payBack")
        view.setText(gameText.string(AdvisorText.payments, Figures.money(lender.payment), BudgetWindow.years(lender.years)), named: "yearly")
        view.fitSpeech(showsFigures: true)
        windows.open(frame, over: parent) { [unowned self, unowned windows] event in
            switch event {
            case .closeRequested, .view(.pressed(control: "cancel")): windows.close(frame)
            case .view(.pressed(control: "borrow")):
                windows.close(frame)
                borrow()
            default: break
            }
        }
    }

    /// Draws the window, with an edge around the portrait.
    func draw(in window: Rectangle) {
        frame.draw(in: window)
        view.outline("portrait", in: window)
    }
}
