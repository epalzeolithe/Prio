import XCTest
@testable import Prio

final class TitleCodecTests: XCTestCase {
    func testParsesPrefix() {
        XCTAssertEqual(TitleCodec.parse("P1 Appeler Paul").priority, .p1)
        XCTAssertEqual(TitleCodec.parse("P1 Appeler Paul").title, "Appeler Paul")
        XCTAssertEqual(TitleCodec.parse("p2: Faire X").priority, .p2)
        XCTAssertEqual(TitleCodec.parse("[P3] Faire X").title, "Faire X")
        XCTAssertEqual(TitleCodec.parse("(P1) - Faire X").title, "Faire X")
    }
    func testIgnoresLookalikes() {
        XCTAssertNil(TitleCodec.parse("P1ano du salon").priority)
        XCTAssertNil(TitleCodec.parse("Appeler P1 plus tard").priority)
        XCTAssertNil(TitleCodec.parse("P4 truc").priority)
    }
    func testRoundTrip() {
        XCTAssertEqual(TitleCodec.compose(priority: .p2, title: "Truc"), "P2 Truc")
        let r = TitleCodec.parse(TitleCodec.compose(priority: .p3, title: "Truc"))
        XCTAssertEqual(r.priority, .p3); XCTAssertEqual(r.title, "Truc")
        XCTAssertEqual(TitleCodec.compose(priority: nil, title: "Truc"), "Truc")
    }
}

final class QuickAddTests: XCTestCase {
    // Mercredi 2 décembre 2026, 10:00
    let now: Date = { var c = DateComponents(); c.year = 2026; c.month = 12; c.day = 2; c.hour = 10; return Calendar.current.date(from: c)! }()
    func p(_ s: String) -> ParsedTask { QuickAddParser.parse(s, now: now) }
    func day(_ d: Int, _ m: Int, _ y: Int = 2026) -> Date { Calendar.current.date(from: DateComponents(year: y, month: m, day: d))! }

    func testFull() {
        let r = p("Appeler Paul demain 15h p1 ! #Travail")
        XCTAssertEqual(r.title, "Appeler Paul")
        XCTAssertEqual(r.priority, .p1)
        XCTAssertTrue(r.favorite)
        XCTAssertEqual(r.listHint, "Travail")
        XCTAssertEqual(r.due, day(3, 12))
        XCTAssertEqual(Calendar.current.component(.hour, from: r.reminder!), 15)
    }
    func testDates() {
        XCTAssertEqual(p("x aujourd'hui").due, day(2, 12))
        XCTAssertEqual(p("x après-demain").due, day(4, 12))
        XCTAssertEqual(p("x vendredi").due, day(4, 12))
        XCTAssertEqual(p("x mercredi").due, day(9, 12))
        XCTAssertEqual(p("x dans 3 jours").due, day(5, 12))
        XCTAssertEqual(p("x dans 2 semaines").due, day(16, 12))
        XCTAssertEqual(p("x le 15/12").due, day(15, 12))
        XCTAssertEqual(p("x le 1/1").due, day(1, 1, 2027))
        XCTAssertEqual(p("x 25 décembre").due, day(25, 12))
        XCTAssertEqual(p("x semaine prochaine").due, day(7, 12))
        XCTAssertEqual(p("buy milk tomorrow").due, day(3, 12))
    }
    func testTimes() {
        XCTAssertEqual(Calendar.current.component(.minute, from: p("x demain 9h30").reminder!), 30)
        XCTAssertEqual(Calendar.current.component(.hour, from: p("x demain 3pm").reminder!), 15)
        XCTAssertEqual(p("x à 8h").due, day(3, 12), "heure passée → demain")
        XCTAssertEqual(p("5 hommes à voir").due, nil)
    }
    func testRecurrenceAndTitle() {
        XCTAssertEqual(p("Sortir les poubelles chaque semaine").recurrence, .weekly)
        XCTAssertEqual(p("Sortir les poubelles chaque semaine").title, "Sortir les poubelles")
        XCTAssertEqual(p("Payer loyer tous les mois").recurrence, .monthly)
        XCTAssertEqual(p("Rien de spécial").title, "Rien de spécial")
        XCTAssertFalse(p("Rien de spécial").hasMetadata)
        XCTAssertFalse(p("Super idée!").favorite)
    }
    func testListResolution() {
        let lists = [TodoList(id: "a", name: "Tâches", isDefault: true), TodoList(id: "b", name: "Travail")]
        XCTAssertEqual(QuickAddParser.resolveList(hint: "trav", lists: lists, fallback: nil), "b")
        XCTAssertEqual(QuickAddParser.resolveList(hint: "inconnue", lists: lists, fallback: nil), "a")
        let t = QuickAddParser.makeTask(from: "Test p2 #travail", lists: lists, defaultListID: nil, now: now)
        XCTAssertEqual(t?.listID, "b"); XCTAssertEqual(t?.priority, .p2); XCTAssertEqual(t?.title, "Test")
    }
}
