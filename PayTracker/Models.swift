import Foundation

let dayNames = ["Monday", "Tuesday", "Wednesday", "Thursday", "Friday", "Saturday"]

struct DayEntry: Codable, Equatable {
    var in1: Date? = nil
    var out1: Date? = nil
    var in2: Date? = nil
    var out2: Date? = nil

    var dayStart: Date? { [in1, in2].compactMap { $0 }.min() }
    var dayEnd: Date? { [out1, out2].compactMap { $0 }.max() }
}

/// How overtime is calculated from the work schedule.
enum ScheduleMode: String, Codable, CaseIterable, Identifiable {
    case mondayDouble
    case monFriSaturdayOT

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mondayDouble: return "Monday double-time (e.g. preload)"
        case .monFriSaturdayOT: return "Mon–Fri + Saturday OT"
        }
    }

    var detail: String {
        switch self {
        case .mondayDouble:
            return "Monday 1st shift is 2×. Other days: straight time up to your daily limit, then 1.5×."
        case .monFriSaturdayOT:
            return "No Monday double-time. Weekdays use your daily OT limit. All Saturday hours are 1.5×."
        }
    }

    func applyDefaults(to s: inout Settings) {
        switch self {
        case .mondayDouble:
            s.monMult = 2
            s.otMult = 1.5
            s.singleLimit = 5
            s.doubleLimit = 8
        case .monFriSaturdayOT:
            s.monMult = 1
            s.otMult = 1.5
            s.singleLimit = 8
            s.doubleLimit = 8
        }
    }
}

struct Settings: Codable, Equatable {
    var rate: Double = 25.27
    var weekStart: Date = Settings.currentMonday()
    var singleLimit: Double = 5
    var doubleLimit: Double = 8
    var otMult: Double = 1.5
    var monMult: Double = 2
    var ilPct: Double = 4.95
    var ssPct: Double = 6.2
    var medPct: Double = 1.45
    var fedPct: Double = 6.5

    var scheduleMode: ScheduleMode = .mondayDouble
    /// Traditional 401(k) % of gross (pre-tax).
    var k401Pct: Double = 6
    /// Roth 401(k) % of gross (post-tax).
    var rothPct: Double = 2
    /// ESPP / stock purchase % of gross (post-tax), if deducted from pay.
    var stockPct: Double = 0
    /// Flat weekly stock purchase $ (post-tax), if not using %.
    var stockFlat: Double = 0
    /// Union dues or similar flat weekly amount.
    var duesFlat: Double = 0
    var setupDone: Bool = false

    static func currentMonday() -> Date {
        var cal = Calendar.current
        cal.firstWeekday = 2
        return cal.dateInterval(of: .weekOfYear, for: Date())?.start ?? Date()
    }

    enum CodingKeys: String, CodingKey {
        case rate, weekStart, singleLimit, doubleLimit, otMult, monMult
        case ilPct, ssPct, medPct, fedPct
        case scheduleMode, k401Pct, rothPct, stockPct, stockFlat, duesFlat, setupDone
    }

    init() {}

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        rate = try c.decodeIfPresent(Double.self, forKey: .rate) ?? 25.27
        weekStart = try c.decodeIfPresent(Date.self, forKey: .weekStart) ?? Settings.currentMonday()
        singleLimit = try c.decodeIfPresent(Double.self, forKey: .singleLimit) ?? 5
        doubleLimit = try c.decodeIfPresent(Double.self, forKey: .doubleLimit) ?? 8
        otMult = try c.decodeIfPresent(Double.self, forKey: .otMult) ?? 1.5
        monMult = try c.decodeIfPresent(Double.self, forKey: .monMult) ?? 2
        ilPct = try c.decodeIfPresent(Double.self, forKey: .ilPct) ?? 4.95
        ssPct = try c.decodeIfPresent(Double.self, forKey: .ssPct) ?? 6.2
        medPct = try c.decodeIfPresent(Double.self, forKey: .medPct) ?? 1.45
        fedPct = try c.decodeIfPresent(Double.self, forKey: .fedPct) ?? 6.5
        scheduleMode = try c.decodeIfPresent(ScheduleMode.self, forKey: .scheduleMode) ?? .mondayDouble
        k401Pct = try c.decodeIfPresent(Double.self, forKey: .k401Pct) ?? 6
        rothPct = try c.decodeIfPresent(Double.self, forKey: .rothPct) ?? 2
        stockPct = try c.decodeIfPresent(Double.self, forKey: .stockPct) ?? 0
        stockFlat = try c.decodeIfPresent(Double.self, forKey: .stockFlat) ?? 0
        duesFlat = try c.decodeIfPresent(Double.self, forKey: .duesFlat) ?? 0
        setupDone = try c.decodeIfPresent(Bool.self, forKey: .setupDone) ?? false
    }

    /// Apply tax % and deduction % from amounts on a real paycheck.
    mutating func calibrate(
        gross: Double,
        federal: Double,
        socialSecurity: Double,
        medicare: Double,
        illinois: Double,
        k401: Double,
        roth: Double,
        stock: Double,
        dues: Double
    ) {
        guard gross > 0 else { return }
        let taxable = max(gross - k401, 0.01)
        fedPct = (federal / taxable * 100 * 100).rounded() / 100
        ssPct = (socialSecurity / gross * 100 * 100).rounded() / 100
        medPct = (medicare / gross * 100 * 100).rounded() / 100
        ilPct = (illinois / taxable * 100 * 100).rounded() / 100
        k401Pct = (k401 / gross * 100 * 100).rounded() / 100
        rothPct = (roth / gross * 100 * 100).rounded() / 100
        stockPct = (stock / gross * 100 * 100).rounded() / 100
        stockFlat = 0
        duesFlat = dues
    }
}

struct DayResult {
    var first = 0.0, second = 0.0, regular = 0.0, over = 0.0, dbl = 0.0, pay = 0.0
    var total: Double { first + second }
}

struct WeekSnapshot: Codable, Identifiable, Equatable {
    var id: UUID = UUID()
    var weekStart: Date
    var days: [DayEntry]
    var rate: Double
    var singleLimit: Double
    var doubleLimit: Double
    var otMult: Double
    var monMult: Double
    var ilPct: Double
    var ssPct: Double
    var medPct: Double
    var fedPct: Double
    var totalHours: Double
    var gross: Double
    var taxes: Double
    var net: Double
    var scheduleModeRaw: String?
    var k401Pct: Double?
    var rothPct: Double?
    var stockPct: Double?
    var stockFlat: Double?
    var duesFlat: Double?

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
        if let raw = scheduleModeRaw, let mode = ScheduleMode(rawValue: raw) {
            s.scheduleMode = mode
        }
        s.k401Pct = k401Pct ?? 0
        s.rothPct = rothPct ?? 0
        s.stockPct = stockPct ?? 0
        s.stockFlat = stockFlat ?? 0
        s.duesFlat = duesFlat ?? 0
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

    switch s.scheduleMode {
    case .mondayDouble:
        if index == 0 {
            // Monday: 1st shift all double time
            r.dbl = r.first
            r.regular = min(r.second, max(s.doubleLimit - r.first, 0))
            r.over = r.second - r.regular
        } else {
            let lim = r.second > 0 ? s.doubleLimit : s.singleLimit
            r.regular = min(t, lim)
            r.over = max(t - lim, 0)
        }
    case .monFriSaturdayOT:
        if index == 5 {
            // Saturday: all hours at OT rate
            r.regular = 0
            r.over = t
            r.dbl = 0
        } else {
            let lim = r.second > 0 ? s.doubleLimit : s.singleLimit
            r.regular = min(t, lim)
            r.over = max(t - lim, 0)
            r.dbl = 0
        }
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
            net: net,
            scheduleModeRaw: settings.scheduleMode.rawValue,
            k401Pct: settings.k401Pct,
            rothPct: settings.rothPct,
            stockPct: settings.stockPct,
            stockFlat: settings.stockFlat,
            duesFlat: settings.duesFlat
        )
        snapshots.insert(snap, at: 0)
        return snap
    }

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

    var preTax401k: Double { gross * settings.k401Pct / 100 }
    var taxableForIncome: Double { max(gross - preTax401k, 0) }

    var fed: Double { taxableForIncome * settings.fedPct / 100 }
    var ss: Double { gross * settings.ssPct / 100 }
    var med: Double { gross * settings.medPct / 100 }
    var il: Double { taxableForIncome * settings.ilPct / 100 }
    var taxes: Double { fed + ss + med + il }

    var roth: Double { gross * settings.rothPct / 100 }
    var stock: Double { gross * settings.stockPct / 100 + settings.stockFlat }
    var dues: Double { settings.duesFlat }

    var net: Double { gross - taxes - preTax401k - roth - stock - dues }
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
