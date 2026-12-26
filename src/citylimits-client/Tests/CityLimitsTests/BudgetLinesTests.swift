@testable import CityLimitsCore
import CityLimitsText
import Testing

@testable import CityLimits

/// The budget window's lines for what mods' scripts have going.
@MainActor
struct BudgetLinesTests {
    private static func outlook(_ money: [(soFar: Int, yearEnd: Int)]) -> BudgetOutlook {
        func year(_ amount: KeyPath<(soFar: Int, yearEnd: Int), Int>) -> BudgetYear {
            var year = BudgetYear(
                taxRate: 7, taxIncome: 0, roadRequest: 0, roadFunded: 0, fireRequest: 0, fireFunded: 0, policeRequest: 0, policeFunded: 0, cut: false)
            year.mods = money.enumerated().map { index, line in
                BudgetYear.ModPay(mod: "fair", id: "e\(index)", name: "Line \(index)", income: max(0, line[keyPath: amount]), cost: max(0, -line[keyPath: amount]))
            }
            return year
        }
        return BudgetOutlook(soFar: year(\.soFar), yearEnd: year(\.yearEnd), fundsAtYearEnd: 0)
    }

    @Test func eachHasALineOnThePageItsMoneyIsOn() {
        let outlook = Self.outlook([(5, 60), (-10, -120), (0, 0), (0, 7)])
        #expect(BudgetWindow.ModLine.all(in: outlook, \.income) == [.init(name: "Line 0", soFar: 5, yearEnd: 60), .init(name: "Line 3", soFar: 0, yearEnd: 7)])
        #expect(BudgetWindow.ModLine.all(in: outlook, \.cost) == [.init(name: "Line 1", soFar: 10, yearEnd: 120)])
    }

    @Test func thosePastTheMostShareTheLast() {
        #expect(BudgetWindow.ModLine.all(in: Self.outlook(Array(repeating: (1, 2), count: 4)), \.income).map(\.name) == (0...3).map { "Line \($0)" })
        let many = BudgetWindow.ModLine.all(in: Self.outlook(Array(repeating: (1, 2), count: 9)), \.income)
        #expect(BudgetWindow.ModLine.all(in: Self.outlook(Array(repeating: (1, 2), count: 9)), \.income, most: 2).map(\.yearEnd) == [2, 16])
        #expect(many.count == BudgetWindow.ModLine.most && many.last == .init(name: gameText.string(BudgetText.moreFromMods), soFar: 6, yearEnd: 12))
    }
}
