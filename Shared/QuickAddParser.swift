import Foundation

/// Résultat de l'analyse d'une phrase de saisie rapide.
/// Exemple : "Appeler Paul demain 15h p1 ! #Travail" → titre, P1, favori, échéance demain, rappel 15h, liste Travail.
struct ParsedTask: Equatable {
    var title = ""
    var priority: Priority?
    var favorite = false
    var due: Date?
    var reminder: Date?
    var recurrence: Recurrence?
    var listHint: String?

    var hasMetadata: Bool { priority != nil || favorite || due != nil || reminder != nil || recurrence != nil || listHint != nil }
}

enum QuickAddParser {
    static let weekdays: [String: Int] = [
        "dimanche": 1, "lundi": 2, "mardi": 3, "mercredi": 4, "jeudi": 5, "vendredi": 6, "samedi": 7,
        "sunday": 1, "monday": 2, "tuesday": 3, "wednesday": 4, "thursday": 5, "friday": 6, "saturday": 7,
    ]
    static let months: [String: Int] = [
        "janvier": 1, "février": 2, "fevrier": 2, "mars": 3, "avril": 4, "mai": 5, "juin": 6, "juillet": 7,
        "août": 8, "aout": 8, "septembre": 9, "octobre": 10, "novembre": 11, "décembre": 12, "decembre": 12,
        "january": 1, "february": 2, "march": 3, "april": 4, "may": 5, "june": 6, "july": 7, "august": 8,
        "september": 9, "october": 10, "november": 11, "december": 12,
        "janv": 1, "févr": 2, "fevr": 2, "avr": 4, "juil": 7, "sept": 9, "oct": 10, "nov": 11, "déc": 12, "dec": 12,
    ]

    static func parse(_ input: String, now: Date = Date(), calendar cal: Calendar = .current) -> ParsedTask {
        var s = " " + input + " "
        var r = ParsedTask()

        // Liste : #Travail
        if let g = take(#"(?<!\S)#(\S+)"#, &s) { r.listHint = g[1] }

        // Priorité : p1 / p2 / p3
        if let g = take(#"(?<!\S)p([1-3])(?!\S)"#, &s) { r.priority = Priority(rawValue: Int(g[1])!) }

        // Favori : ! ou ★ isolé
        if take(#"(?<!\S)(?:!|★|⭐️?|@fav(?:ori)?)(?!\S)"#, &s) != nil { r.favorite = true }

        // Récurrence
        if take(#"\b(?:du lundi au vendredi|en semaine|weekdays)\b"#, &s) != nil { r.recurrence = .weekdays }
        else if take(#"\b(?:chaque jour|tous les jours|every ?day|daily|quotidien(?:ne)?)\b"#, &s) != nil { r.recurrence = .daily }
        else if take(#"\b(?:chaque semaine|toutes les semaines|every ?week|weekly|hebdo(?:madaire)?)\b"#, &s) != nil { r.recurrence = .weekly }
        else if take(#"\b(?:chaque mois|tous les mois|every ?month|monthly|mensuel(?:le)?)\b"#, &s) != nil { r.recurrence = .monthly }
        else if take(#"\b(?:chaque an(?:née)?|tous les ans|every ?year|yearly|annuel(?:le)?)\b"#, &s) != nil { r.recurrence = .yearly }

        // Heure
        var time: (h: Int, m: Int)?
        if let g = take(#"(?:\b(?:à|a|at|vers)\s+)?\b(\d{1,2})\s?(?:h|:)\s?(\d{2})?(?![\p{L}\d])"#, &s), let h = Int(g[1]), h < 24 {
            time = (h, Int(g[2]) ?? 0)
        } else if let g = take(#"\b(\d{1,2})(?::(\d{2}))?\s?(am|pm)\b"#, &s), var h = Int(g[1]), h <= 12 {
            if g[3].lowercased() == "pm", h < 12 { h += 12 }
            if g[3].lowercased() == "am", h == 12 { h = 0 }
            time = (h, Int(g[2]) ?? 0)
        }

        // Date
        let today = cal.startOfDay(for: now)
        var day: Date?
        if take(#"\b(?:après-demain|apres-demain|day after tomorrow)\b"#, &s) != nil { day = today.addingDays(2, cal) }
        else if take(#"\b(?:demain|tomorrow)\b"#, &s) != nil { day = today.addingDays(1, cal) }
        else if take(#"\b(?:ce soir|tonight)\b"#, &s) != nil { day = today; time = time ?? (18, 0) }
        else if take(#"\b(?:aujourd['’]hui|today)\b"#, &s) != nil { day = today }
        else if let g = take(#"\b(?:dans|in)\s+(\d+)\s+(jours?|semaines?|mois|days?|weeks?|months?)\b"#, &s), let n = Int(g[1]) {
            let u = g[2].lowercased()
            if u.hasPrefix("j") || u.hasPrefix("d") { day = today.addingDays(n, cal) }
            else if u.hasPrefix("s") || u.hasPrefix("w") { day = today.addingDays(7 * n, cal) }
            else { day = cal.date(byAdding: .month, value: n, to: today) }
        }
        else if take(#"\b(?:la )?(?:semaine prochaine|next week)\b"#, &s) != nil {
            let wd = cal.component(.weekday, from: today)
            day = today.addingDays((9 - wd) % 7 == 0 ? 7 : (9 - wd) % 7, cal)
        }
        else if let g = take(#"(?:\b(?:le|on|pour|for|ce|next|ce prochain)\s+)?\b(dimanche|lundi|mardi|mercredi|jeudi|vendredi|samedi|sunday|monday|tuesday|wednesday|thursday|friday|saturday)(?:\s+prochain)?\b"#, &s),
                let target = weekdays[g[1].lowercased()] {
            let cur = cal.component(.weekday, from: today)
            var diff = (target - cur + 7) % 7
            if diff == 0 { diff = 7 }
            day = today.addingDays(diff, cal)
        }
        else if let g = take(#"(?:\b(?:le|on|pour|for)\s+)?\b(\d{1,2})/(\d{1,2})(?:/(\d{2,4}))?\b"#, &s), let d = Int(g[1]), let m = Int(g[2]) {
            day = resolve(day: d, month: m, year: Int(g[3]), today: today, cal: cal)
        }
        else if let g = take(#"(?:\b(?:le|on|pour|for)\s+)?\b(\d{1,2})(?:er)?\s+(janvier|f[ée]vrier|mars|avril|mai|juin|juillet|ao[uû]t|septembre|octobre|novembre|d[ée]cembre|january|february|march|april|may|june|july|august|september|october|november|december|janv|f[ée]vr|avr|juil|sept|oct|nov|d[ée]c)\.?(?:\s+(\d{4}))?\b"#, &s),
                let d = Int(g[1]), let m = months[g[2].lowercased()] {
            day = resolve(day: d, month: m, year: Int(g[3]), today: today, cal: cal)
        }

        if let t = time {
            let base = day ?? today
            r.due = base
            r.reminder = cal.date(bySettingHour: t.h, minute: t.m, second: 0, of: base)
            if day == nil, let rem = r.reminder, rem < now {   // heure déjà passée → demain
                r.due = today.addingDays(1, cal)
                r.reminder = cal.date(bySettingHour: t.h, minute: t.m, second: 0, of: r.due!)
            }
        } else {
            r.due = day
        }
        if r.recurrence != nil, r.due == nil { r.due = today }

        r.title = cleanTitle(s)
        return r
    }

    /// Ramène les tournures dictées à la syntaxe de saisie rapide :
    /// "priorité un" → "p1", "à 15 heures 30" → "à 15h30", "dièse travail" → "#travail".
    static func normalizeSpoken(_ input: String) -> String {
        var s = input
        func replace(_ pattern: String, _ template: String) {
            s = s.replacingOccurrences(of: pattern, with: template, options: [.regularExpression, .caseInsensitive])
        }
        for (digit, words) in [("1", "1|une?"), ("2", "2|deux"), ("3", "3|trois")] {
            replace(#"(?<!\S)(?:(?:en\s+)?priorité|p)\s*(?:"# + words + #")(?!\S)"#, "p" + digit)
        }
        replace(#"(?<!\S)(à|vers)\s+midi(?!\S)"#, "$1 12h")
        replace(#"(?<!\S)(à|vers)\s+(\d{1,2})\s*heures?(?:\s+(\d{2}))?(?!\S)"#, "$1 $2h$3")
        replace(#"(?<!\S)(?:dièse|hashtag)\s+(?=\S)"#, "#")
        replace(#"(?<!\S)(?:en favori|point d['’]exclamation)(?!\S)"#, "!")
        return s
    }

    /// Construit une tâche prête à être créée.
    static func makeTask(from text: String, lists: [TodoList], defaultListID: String?, now: Date = Date()) -> TodoTask? {
        let p = parse(text, now: now)
        guard !p.title.isEmpty else { return nil }
        let list = resolveList(hint: p.listHint, lists: lists, fallback: defaultListID)
        guard let list else { return nil }
        var t = TodoTask.new(title: p.title, listID: list)
        t.priority = p.priority; t.isFavorite = p.favorite
        t.due = p.due; t.reminder = p.reminder; t.recurrence = p.recurrence
        return t
    }

    static func resolveList(hint: String?, lists: [TodoList], fallback: String?) -> String? {
        if let hint {
            let h = hint.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil)
            func norm(_ n: String) -> String { n.folding(options: [.diacriticInsensitive, .caseInsensitive], locale: nil).replacingOccurrences(of: " ", with: "") }
            if let l = lists.first(where: { norm($0.name) == h }) ?? lists.first(where: { norm($0.name).hasPrefix(h) }) { return l.id }
        }
        return fallback ?? lists.first(where: \.isDefault)?.id ?? lists.first?.id
    }

    // MARK: Utilitaires

    private static func resolve(day: Int, month: Int, year: Int?, today: Date, cal: Calendar) -> Date? {
        var c = DateComponents(); c.day = day; c.month = month
        if let year { c.year = year < 100 ? 2000 + year : year }
        else {
            c.year = cal.component(.year, from: today)
            if let d = cal.date(from: c), d < today { c.year! += 1 }
        }
        return cal.date(from: c)
    }

    private static func cleanTitle(_ s: String) -> String {
        var t = s.replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespaces)
        // Mots de liaison orphelins en fin de phrase ("Appeler Paul à")
        while let r = t.range(of: #"\s+(?:à|a|at|le|la|pour|for|on|vers|dans|in|ce|à la)$"#, options: [.regularExpression, .caseInsensitive]) {
            t.removeSubrange(r)
        }
        return t.trimmingCharacters(in: CharacterSet.whitespaces.union(CharacterSet(charactersIn: ",;:-–")))
    }

    /// Retire la première occurrence du motif et renvoie les groupes capturés.
    private static func take(_ pattern: String, _ s: inout String) -> [String]? {
        guard let re = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else { return nil }
        let ns = s as NSString
        guard let m = re.firstMatch(in: s, range: NSRange(location: 0, length: ns.length)) else { return nil }
        var groups: [String] = []
        for i in 0..<m.numberOfRanges {
            let r = m.range(at: i)
            groups.append(r.location == NSNotFound ? "" : ns.substring(with: r))
        }
        s = ns.replacingCharacters(in: m.range, with: " ")
        return groups
    }
}

private extension Date {
    func addingDays(_ n: Int, _ cal: Calendar) -> Date { cal.date(byAdding: .day, value: n, to: self) ?? self }
}
