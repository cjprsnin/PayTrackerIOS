import Foundation

let dayNames = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

struct DayEntry: Codable, Equatable {
    var in1: Date? = nil
    var out1: Date? = nil
    var in2: Date? = nil
    var out2: Date? = nil

    /// Earliest clock-in of the day (1st or 2nd shift).
    var dayStart: Date? {
        [in1, in2].compactMap { $0 }.min()
    }

    /// Latest clock-out of the day (1st or 2nd shift).
    var dayEnd: Date? {
        [out1, out2].compactMap { $0 }.max()
    }
}

struct Settings: Codable, Equatable {
    var rate: Double = 0
    var weekStart: Date = Settings.currentMonday()
    var singleLimit: Double = 5      // hours before overtime, single shift day
    var doubleLimit: Double = 8      // total hours before overtime, double shift day
    var otMult: Double = 1.5
    var monMult: Double = 2          // Monday 1st shift
    var ilPct: Double = 4.95
    var ssPct: Double = 6.2
    var medPct: Double = 1.45
    var fedPct: Double = 10          // placeholder estimate

    static func currentMonday() -> Date {
        var cal = Calendar.current
        cal.firstWeekday = 2
        return cal.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
    }
}

struct DayResult {
    var first = 0.0, second = 0.0, regular = 0.0, over = 0.0, dbl = 0.0, pay = 0.0
    var total: Double { first + second }
}

/// Frozen copy of a completed week so you can check hours against a paycheck later.
struct WeekSnapshot: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var weekStart: Date
    var days: [DayEntry]
    /// Settings used when the snapshot was taken (so later rule changes don't rewrite history).
    var rate: Double
    var singleLimit: Double
    var doubleLimit: Double
    var otMult: Double
    var monMult: Double
    var ilPct: Double
    var ssPct: Double
    var medPct: Double
    var fedPct: Double
    /// Precomputed so the list stays fast and numbers stay stable.
    var totalHours: Double
    var gross: Double
    var taxes: Double
    var net: Double

    var settingsForCompute: Settings {
        var s = Settings()
        s.rate = rate
        s.singleLimit = singleLimit
        s.doubleLimit = doubleLimit
        s.otMult = otMult
        s.monMult = monMult
        s.ilPct = ilPct
        s.ssPct = ssPct
        s.medPct = medPct
        s.fedPct = fedPct
        s.weekStart = weekStart
        return s
    }

    var results: [DayResult] {
        days.indices.map { compute(day: days[$0], index: $0, s: settingsForCompute) }
    }
}

func minutes(_ d: Date?) -> Int? {
    guard let d = d else { return nil }
    let c = Calendar.current.dateComponents([.hour, .minute], from: d)
    return (c.hour ?? 0) * 60 + (c.minute ?? 0)
}

// Clock-out minus clock-in; shifts past midnight wrap around.
func shiftHours(_ a: Date?, _ b: Date?) -> Double {
    guard let x = minutes(a), let y = minutes(b) else { return 0 }
    let diff = ((y - x) % 1440 + 1440) % 1440
    return (Double(diff) / 60 * 100).rounded() / 100
}

func compute(day: DayEntry, index: Int, s: Settings) -> DayResult {
    var r = DayResult()
    r.first = shiftHours(day.in1, day.out1)
    r.second = shiftHours(day.in2, day.out2)
    let t = r.total
    if index == 0 {
        // Monday: 1st shift all double time; 2nd shift 1x until day total hits the double-shift limit, then 1.5x
        r.dbl = r.first
        r.regular = min(r.second, max(s.doubleLimit - r.first, 0))
        r.over = r.second - r.regular
    } else {
        let lim = r.second > 0 ? s.doubleLimit : s.singleLimit
        r.regular = min(t, lim)
        r.over = max(t - lim, 0)
    }
    r.pay = s.rate * (r.regular + r.over * s.otMult + r.dbl * s.monMult)
    return r
}

struct Saved: Codable {
    var settings: Settings
    var days: [DayEntry]
    var snapshots: [WeekSnapshot]
}

final class Store: ObservableObject {
    @Published var settings: Settings { didSet { save() } }
    @Published var days: [DayEntry] { didSet { save() } }
    @Published var snapshots: [WeekSnapshot] { didSet { save() } }
    private let key = "payTrackerV1"

    init() {
        if let data = UserDefaults.standard.data(forKey: key),
           let saved = try? JSONDecoder().decode(Saved.self, from: data),
           saved.days.count == 6 {
            settings = saved.settings
            days = saved.days
            snapshots = saved.snapshots
        } else if let data = UserDefaults.standard.data(forKey: key),
                  // Migrate older saves that had no snapshots field
                  let old = try? JSONDecoder().decode(OldSaved.self, from: data),
                  old.days.count == 6 {
            settings = old.settings
            days = old.days
            snapshots = []
        } else {
            settings = Settings()
            days = Array(repeating: DayEntry(), count: 6)
            snapshots = []
        }
    }

    private struct OldSaved: Codable {
        var settings: Settings
        var days: [DayEntry]
    }

    private func save() {
        if let data = try? JSONEncoder().encode(Saved(settings: settings, days: days, snapshots: snapshots)) {
            UserDefaults.standard.set(data, forKey: key)
        }
    }

    func clearTimes() { days = Array(repeating: DayEntry(), count: 6) }

    /// Capture the current week (times + numbers) so you can check it against a paycheck later.
    @discardableResult
    func saveSnapshot() -> WeekSnapshot {
        let snap = WeekSnapshot(
            weekStart: settings.weekStart,
            days: days,
            rate: settings.rate,
            singleLimit: settings.singleLimit,
            doubleLimit: settings.doubleLimit,
            otMult: settings.otMult,
            monMult: settings.monMult,
            ilPct: settings.ilPct,
            ssPct: settings.ssPct,
            medPct: settings.medPct,
            fedPct: settings.fedPct,
            totalHours: totalHours,
            gross: gross,
            taxes: taxes,
            net: net
        )
        snapshots.insert(snap, at: 0)
        return snap
    }

    /// Snapshot, then move weekStart to the following Monday and clear times.
    func saveSnapshotAndAdvance() {
        saveSnapshot()
        if let next = Calendar.current.date(byAdding: .day, value: 7, to: settings.weekStart) {
            settings.weekStart = next
        }
        clearTimes()
    }

    func deleteSnapshot(_ id: UUID) {
        snapshots.removeAll { $0.id == id }
    }

    var results: [DayResult] { days.indices.map { compute(day: days[$0], index: $0, s: settings) } }
    var gross: Double { results.reduce(0) { $0 + $1.pay } }
    var totalHours: Double { results.reduce(0) { $0 + $1.total } }
    var fed: Double { gross * settings.fedPct / 100 }
    var ss: Double { gross * settings.ssPct / 100 }
    var med: Double { gross * settings.medPct / 100 }
    var il: Double { gross * settings.ilPct / 100 }
    var taxes: Double { fed + ss + med + il }
    var net: Double { gross - taxes }
}

func money(_ v: Double) -> String { v.formatted(.currency(code: "USD")) }
func hrs(_ v: Double) -> String { String(format: "%.2f", v) }
func timeOnly(_ d: Date?) -> String {
    guard let d else { return "—" }
    return d.formatted(Date.FormatStyle(date: .omitted, time: .shortened))
}

func weekLabel(_ start: Date) -> String {
    let end = Calendar.current.date(byAdding: .day, value: 5, to: start) ?? start
    let f = Date.FormatStyle().month(.abbreviated).day()
    return "\(start.formatted(f)) – \(end.formatted(f))"
}
