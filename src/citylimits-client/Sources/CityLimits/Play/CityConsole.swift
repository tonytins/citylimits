import CityLimitsCore
import CityLimitsText

/// What the developer console does with a line, and all it has said. It knows nothing of its window.
/// Cheats wait for `testingcheats true`, which lasts until the city is left, so none is a slip of the
/// keys. Mods' scripts are heard here too, and theirs don't wait.
@MainActor
final class CityConsole {
    private static let maxLines = 500
    /// Why a script's run was refused where the clock isn't the city's own.
    static let notHere = "notHere"
    // How long a run may take of each frame, which leaves the window time to draw.
    private static let frameShare = Duration.milliseconds(12)

    private let city: CitySimulation
    // Whether the city is outside a region, whose clock is everyone's.
    private let isAlone: Bool
    private let carryOut: (CityCommand, @escaping CityOrders.Answer) -> Void
    private(set) var lines = [gameText.string(ConsoleText.welcome)]
    private(set) var allowsCheats = false
    private var stepsLeft = 0

    var isRunning: Bool { stepsLeft > 0 }

    init(city: CitySimulation, isAlone: Bool, carryOut: @escaping (CityCommand, @escaping CityOrders.Answer) -> Void) {
        (self.city, self.isAlone, self.carryOut) = (city, isAlone, carryOut)
    }

    /// Does what a line says, or says why not.
    func take(_ text: String) {
        say(gameText.string(ConsoleText.echo, text))
        do throws(FormatError) { carryOut(try ConsoleLine(text)) } catch { say(error.message) }
    }

    private func carryOut(_ line: ConsoleLine) {
        guard allowsCheats || !line.isCheat else { return say(.needsCheats) }
        switch line {
        case .help: gameText.lines(ConsoleText.help).forEach(say)
        case .clear: lines = []
        case .status: sayStatus()
        case .frameRate:
            FrameRate.isShown.toggle()
            say(FrameRate.isShown ? .frameRateOn : .frameRateOff)
        case .testingCheats(let isOn):
            if let isOn { allowsCheats = isOn }
            say(allowsCheats ? .cheatsOn : .cheatsOff)
        case .run(let months):
            guard isAlone else { return say(.notHere) }
            begin(months: months)
        case .stop:
            guard isRunning else { return say(.notRunning) }
            stepsLeft = 0
            say(gameText.string(ConsoleText.stopped, city.date))
        case .city(let command): order(command)
        }
    }

    private func order(_ command: CityCommand) {
        guard !command.isRegionOnly else { return say(.regionsAlone) }
        guard !command.isScriptOnly else { return say(.scriptsAlone) }
        guard isAlone || !command.isOfflineOnly else { return say(.notHere) }
        carryOut(command) { [weak self] result in
            switch result {
            case .done?: self?.say(.done)
            case .built(let result)? where result.changed: self?.say(gameText.string(ConsoleText.built, Figures.money(result.cost)))
            // By the names the server's lines give them.
            case .built(let result)?: self?.say(gameText.string(ConsoleText.refused, "\(result.reason)"))
            case .refused(let reason)?: self?.say(gameText.string(ConsoleText.refused, "\(reason)"))
            case nil: self?.say(.notTaken)
            }
        }
    }

    /// Runs the city on for a mod's script, or says why not. A run that's going isn't cut short: a script
    /// that asks for one each month would never let it end.
    func run(months: Int) -> String? {
        guard isAlone else { return Self.notHere }
        guard !isRunning else { return "alreadyRunning" }
        begin(months: months)
        return nil
    }

    private func begin(months: Int) {
        stepsLeft = months * CityCalendar.stepsPerMonth
        say(gameText.string(ConsoleText.running, months))
    }

    /// Runs the city on for a part of a frame, while there's a run to do.
    func runOn() {
        let clock = ContinuousClock()
        let end = clock.now + Self.frameShare
        while isRunning {
            city.tick()
            stepsLeft -= 1
            if clock.now >= end { break }
        }
        if !isRunning { say(gameText.string(ConsoleText.ran, city.date)) }
    }

    private func sayStatus() {
        let opinion = city.mayorOpinion()
        say(gameText.string(ConsoleText.statusTime, city.name, city.date, city.tickCount))
        say(gameText.string(ConsoleText.statusMoney, Figures.count(city.census.cityPopulation), Figures.money(city.treasury.funds), city.budget.taxRate))
        say(gameText.string(ConsoleText.statusRating, city.rating.value, opinion.goal))
        say(opinion.topics.map { gameText.string(ConsoleText.statusTopic, gameText.string(CityPanelWindow.name(of: $0.topic)), $0.points) }.joined(separator: ", "))
        for service in city.definitions.publicServices {
            say(gameText.string(ConsoleText.statusService, service.name, city.cover(of: service.id), city.budget.funding(ofPublicService: service.id)))
        }
        for effect in city.effectsAtWork {
            let mod = city.definitions.mods.first { $0.id == effect.mod }?.name ?? effect.mod
            say(effect.monthsLeft.map { gameText.string(ConsoleText.statusEffectMonths, effect.name, mod, $0) } ?? gameText.string(ConsoleText.statusEffect, effect.name, mod))
        }
    }

    private func say(_ text: ConsoleText) { say(gameText.string(text)) }

    /// Adds what someone said, a row for each line of it.
    func say(_ text: String) {
        lines += text.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        if lines.count > Self.maxLines { lines.removeFirst(lines.count - Self.maxLines) }
    }
}
