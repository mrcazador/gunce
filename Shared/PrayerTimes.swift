import Foundation

/// Istanbul prayer times, computed on the device so the app and the Lock Screen widget work
/// offline. The method follows Diyanet's: Fajr (İmsak) at 18° and Isha (Yatsı) at 17° below
/// the horizon, Asr at one shadow length, and Diyanet's safety minutes (temkin) of −7 for
/// sunrise, +5 for noon, +4 for Asr and +7 for sunset. Checked against Diyanet's published
/// Istanbul table on 7 December and 21 June 2026: every time matched to the minute.
enum PrayerTimes {
    struct Prayer: Identifiable, Hashable {
        let name: String
        /// Three letters, for the day's table on the small widget.
        let shortName: String
        let symbol: String
        let date: Date
        var id: Date { date }
    }

    /// Istanbul's centre, as Diyanet uses it for the city.
    static let latitude = 41.0082
    static let longitude = 28.9784
    static let timeZone = TimeZone(identifier: "Europe/Istanbul") ?? TimeZone(secondsFromGMT: 3 * 3600)!

    private static let names = ["İmsak", "Güneş", "Öğle", "İkindi", "Akşam", "Yatsı"]
    private static let shortNames = ["İms", "Gün", "Öğl", "İki", "Akş", "Yat"]
    private static let symbols = ["moon.stars", "sunrise", "sun.max", "sun.min", "sunset", "moon"]
    /// Diyanet's temkin, in minutes, for İmsak, Güneş, Öğle, İkindi, Akşam, Yatsı.
    private static let adjustments: [Double] = [0, -7, 5, 4, 7, 0]

    /// The six times of the Istanbul day that contains `date`.
    static func day(_ date: Date) -> [Prayer] {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        guard let year = parts.year, let month = parts.month, let dayOfMonth = parts.day,
              let midnight = calendar.date(from: parts)
        else { return [] }
        let offset = Double(timeZone.secondsFromGMT(for: midnight)) / 3600
        return compute(year: year, month: month, day: dayOfMonth, offset: offset).enumerated().map { index, minutes in
            Prayer(
                name: names[index],
                shortName: shortNames[index],
                symbol: symbols[index],
                date: midnight.addingTimeInterval((minutes + 0.5).rounded(.down) * 60)
            )
        }
    }

    /// Today's and the next days' times after `now`, in order.
    static func upcoming(after now: Date, days: Int = 2) -> [Prayer] {
        (0...days)
            .flatMap { day(now.addingTimeInterval(Double($0) * 86_400)) }
            .filter { $0.date > now }
    }

    /// The last prayer time at or before `now`.
    static func previous(before now: Date) -> Prayer? {
        (day(now.addingTimeInterval(-86_400)) + day(now)).last { $0.date <= now }
    }

    /// The next prayer time after `now`.
    static func next(after now: Date) -> Prayer? {
        upcoming(after: now).first
    }

    // MARK: - Astronomy

    private static func compute(year: Int, month: Int, day: Int, offset: Double) -> [Double] {
        let jDate = julian(year: year, month: month, day: day) - longitude / 360

        func noon(_ t: Double) -> Double {
            fix(12 - sun(jDate + t).equation, 24)
        }
        func angleTime(_ angle: Double, _ t: Double, beforeNoon: Bool) -> Double {
            let decl = sun(jDate + t).declination
            let x = (-sin(rad(angle)) - sin(rad(decl)) * sin(rad(latitude))) / (cos(rad(decl)) * cos(rad(latitude)))
            let hours = deg(acos(min(1, max(-1, x)))) / 15
            return noon(t) + (beforeNoon ? -hours : hours)
        }
        func asrTime(_ t: Double) -> Double {
            let decl = sun(jDate + t).declination
            let angle = -deg(atan(1 / (1 + tan(rad(abs(latitude - decl))))))
            return angleTime(angle, t, beforeNoon: false)
        }

        // Two passes: the first guesses the hour of each time, the second refines it.
        var t: [Double] = [5, 6, 12, 13, 18, 18]
        for _ in 0..<2 {
            let p = t.map { $0 / 24 }
            t = [
                angleTime(18, p[0], beforeNoon: true),
                angleTime(0.833, p[1], beforeNoon: true),
                noon(p[2]),
                asrTime(p[3]),
                angleTime(0.833, p[4], beforeNoon: false),
                angleTime(17, p[5], beforeNoon: false),
            ]
        }
        // Minutes after local midnight.
        return t.enumerated().map { index, hours in
            (hours + offset - longitude / 15) * 60 + adjustments[index]
        }
    }

    private static func julian(year: Int, month: Int, day: Int) -> Double {
        var y = Double(year), m = Double(month)
        if m <= 2 {
            y -= 1
            m += 12
        }
        let a = (y / 100).rounded(.down)
        let b = 2 - a + (a / 4).rounded(.down)
        return (365.25 * (y + 4716)).rounded(.down) + (30.6001 * (m + 1)).rounded(.down) + Double(day) + b - 1524.5
    }

    /// The sun's declination (degrees) and the equation of time (hours) for a Julian date.
    private static func sun(_ jd: Double) -> (declination: Double, equation: Double) {
        let d = jd - 2_451_545.0
        let g = fix(357.529 + 0.98560028 * d, 360)
        let q = fix(280.459 + 0.98564736 * d, 360)
        let l = fix(q + 1.915 * sin(rad(g)) + 0.020 * sin(rad(2 * g)), 360)
        let e = 23.439 - 0.00000036 * d
        let ra = fix(deg(atan2(cos(rad(e)) * sin(rad(l)), cos(rad(l)))) / 15, 24)
        return (deg(asin(sin(rad(e)) * sin(rad(l)))), q / 15 - ra)
    }

    private static func fix(_ a: Double, _ b: Double) -> Double { a - b * (a / b).rounded(.down) }
    private static func rad(_ d: Double) -> Double { d * .pi / 180 }
    private static func deg(_ r: Double) -> Double { r * 180 / .pi }

    /// "1 sa 12 dk" or "12 dk" until `date`.
    static func remaining(until date: Date, from now: Date) -> String {
        let minutes = minutesLeft(until: date, from: now)
        return minutes >= 60 ? "\(minutes / 60) sa \(minutes % 60) dk" : "\(minutes) dk"
    }
}
