import SwiftUI

struct OptTime: View {
    @Binding var value: Date?

    var body: some View {
        if let v = value {
            HStack(spacing: 4) {
                DatePicker("", selection: Binding(get: { v }, set: { value = $0 }),
                           displayedComponents: .hourAndMinute)
                    .labelsHidden()
                Button { value = nil } label: { Image(systemName: "xmark.circle.fill") }
                    .buttonStyle(.borderless)
                    .foregroundStyle(.secondary)
            }
        } else {
            Button("Set") {
                value = Date()
            }
            .buttonStyle(.bordered)
        }
    }
}

struct ShiftRow: View {
    let label: String
    @Binding var tin: Date?
    @Binding var tout: Date?

    var body: some View {
        HStack {
            Text(label).foregroundStyle(.secondary).frame(width: 64, alignment: .leading)
            Spacer()
            OptTime(value: $tin)
            OptTime(value: $tout)
        }
    }
}

struct ContentView: View {
    @StateObject private var store = Store()
    @State private var showClear = false
    @State private var showSnapshotConfirm = false
    @State private var showSetup = false

    func dayDate(_ i: Int) -> Date {
        Calendar.current.date(byAdding: .day, value: i, to: store.settings.weekStart) ?? store.settings.weekStart
    }

    func dateText(_ i: Int) -> String {
        dayDate(i).formatted(.dateTime.month(.abbreviated).day())
    }

    /// True once the calendar day is over (before today).
    func isPastDay(_ i: Int) -> Bool {
        Calendar.current.startOfDay(for: dayDate(i)) < Calendar.current.startOfDay(for: Date())
    }

    func detail(_ r: DayResult, monMult: Double, otMult: Double) -> String {
        guard r.total > 0 else { return "No hours entered" }
        var parts = ["\(hrs(r.total)) hrs"]
        if r.dbl > 0 { parts.append("\(hrs(r.dbl)) at \(monMult)x") }
        if r.regular > 0 { parts.append("\(hrs(r.regular)) regular") }
        if r.over > 0 { parts.append("\(hrs(r.over)) at \(otMult)x") }
        return parts.joined(separator: " | ")
    }

    /// Hours from Monday through the day *before* index `i`.
    func runningBefore(_ i: Int) -> Double {
        store.results.prefix(i).reduce(0) { $0 + $1.total }
    }

    /// Hours from Monday through day `i` inclusive.
    func runningThrough(_ i: Int) -> Double {
        store.results.prefix(i + 1).reduce(0) { $0 + $1.total }
    }

    @ViewBuilder
    func daySummaryRows(r: DayResult, index: Int) -> some View {
        HStack {
            Text("Week so far")
            Spacer()
            Text("\(hrs(runningBefore(index))) hrs")
                .monospacedDigit()
        }
        .foregroundStyle(.secondary)

        HStack {
            Text("Day total")
            Spacer()
            Text("\(hrs(r.total)) hrs")
                .fontWeight(.semibold)
                .monospacedDigit()
        }
        .foregroundStyle(r.total > 0 ? .primary : .secondary)

        Text(detail(r, monMult: store.settings.monMult, otMult: store.settings.otMult))
            .font(.footnote).foregroundStyle(.secondary)

        HStack {
            Text("Running total")
            Spacer()
            Text("\(hrs(runningThrough(index))) hrs")
                .fontWeight(.semibold)
                .monospacedDigit()
        }
        .foregroundStyle(runningThrough(index) > 0 ? .primary : .secondary)
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Estimated take-home pay").font(.subheadline).foregroundStyle(.secondary)
                        Text(money(store.net))
                            .font(.system(size: 40, weight: .heavy))
                            .foregroundStyle(.green)
                        Text("Gross \(money(store.gross))  |  Taxes \(money(store.taxes))  |  \(hrs(store.totalHours)) hrs")
                            .font(.footnote)
                    }
                    .padding(.vertical, 4)
                }

                ForEach(0..<6, id: \.self) { i in
                    let r = store.results[i]
                    let past = isPastDay(i)
                    Section {
                        if past {
                            // Past day: hours summary; expand to edit if needed
                            daySummaryRows(r: r, index: i)
                            DisclosureGroup("Edit times") {
                                ShiftRow(label: "1st shift", tin: $store.days[i].in1, tout: $store.days[i].out1)
                                ShiftRow(label: "2nd shift", tin: $store.days[i].in2, tout: $store.days[i].out2)
                            }
                            .font(.subheadline)
                        } else {
                            // Today or future: shifts + running totals
                            HStack {
                                Text("Week so far")
                                Spacer()
                                Text("\(hrs(runningBefore(i))) hrs")
                                    .monospacedDigit()
                            }
                            .foregroundStyle(.secondary)
                            ShiftRow(label: "1st shift", tin: $store.days[i].in1, tout: $store.days[i].out1)
                            ShiftRow(label: "2nd shift", tin: $store.days[i].in2, tout: $store.days[i].out2)
                            HStack {
                                Text("Day total")
                                Spacer()
                                Text("\(hrs(r.total)) hrs")
                                    .fontWeight(.semibold)
                                    .monospacedDigit()
                            }
                            .foregroundStyle(r.total > 0 ? .primary : .secondary)
                            Text(detail(r, monMult: store.settings.monMult, otMult: store.settings.otMult))
                                .font(.footnote).foregroundStyle(.secondary)
                            HStack {
                                Text("Running total")
                                Spacer()
                                Text("\(hrs(runningThrough(i))) hrs")
                                    .fontWeight(.semibold)
                                    .monospacedDigit()
                            }
                            .foregroundStyle(runningThrough(i) > 0 ? .primary : .secondary)
                        }
                    } header: {
                        HStack {
                            Text("\(dayNames[i])  \(dateText(i))")
                            if past {
                                Text("· done")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                                    .fontWeight(.regular)
                            }
                            Spacer()
                            if r.total > 0 {
                                Text("\(hrs(r.total)) hrs")
                                    .foregroundStyle(.secondary)
                                    .fontWeight(.regular)
                            }
                            Text(money(r.pay)).fontWeight(.bold)
                        }
                        .font(.headline)
                        .textCase(nil)
                        .foregroundStyle(.primary)
                    }
                }

                Section("Paycheck breakdown") {
                    line("Gross pay", store.gross)
                    if store.preTax401k > 0 { line("401(k) pre-tax", -store.preTax401k) }
                    line("Federal income tax", store.fed)
                    line("Social Security", store.ss)
                    line("Medicare", store.med)
                    line("Illinois income tax", store.il)
                    line("Total taxes", store.taxes)
                    if store.roth > 0 { line("Roth 401(k)", -store.roth) }
                    if store.stock > 0 { line("Stock purchase", -store.stock) }
                    if store.dues > 0 { line("Dues / other", -store.dues) }
                    HStack {
                        Text("Estimated take-home").fontWeight(.bold)
                        Spacer()
                        Text(money(store.net)).fontWeight(.bold)
                    }
                }

                Section {
                    NavigationLink {
                        SnapshotListView(store: store)
                    } label: {
                        HStack {
                            Text("Previous weeks")
                            Spacer()
                            if !store.snapshots.isEmpty {
                                Text("\(store.snapshots.count)")
                                    .foregroundStyle(.secondary)
                                    .font(.subheadline)
                            }
                        }
                    }

                    Button("Save week snapshot…") { showSnapshotConfirm = true }

                    NavigationLink("Rate, schedule, taxes & deductions") {
                        SettingsView(store: store)
                    }
                    Button("Run setup wizard…") { showSetup = true }
                    Button("Clear this week's times", role: .destructive) { showClear = true }
                } footer: {
                    Text("Save a snapshot before clearing or starting a new week so you can verify hours against your paycheck. Unpaid breaks are not subtracted: use the 2nd shift for time after a break. Calibrate taxes from a real paycheck in Settings. Everything is saved on this device only.")
                }
            }
            .navigationTitle("Pay Tracker")
            .confirmationDialog("Clear all times for this week?", isPresented: $showClear, titleVisibility: .visible) {
                Button("Clear times", role: .destructive) { store.clearTimes() }
            }
            .confirmationDialog("Save this week?", isPresented: $showSnapshotConfirm, titleVisibility: .visible) {
                Button("Save snapshot only") { store.saveSnapshot() }
                Button("Save & start next week") { store.saveSnapshotAndAdvance() }
            } message: {
                Text("Keeps the hours and pay numbers so you can check them when you get paid. “Save & start next week” also advances the week date and clears the times.")
            }
            .sheet(isPresented: $showSetup) {
                NavigationStack {
                    SetupWizardView(store: store, isPresented: $showSetup)
                }
            }
            .onAppear {
                if !store.settings.setupDone {
                    showSetup = true
                }
            }
        }
    }

    func line(_ label: String, _ v: Double) -> some View {
        HStack { Text(label); Spacer(); Text(money(v)) }
    }
}

// MARK: - Previous weeks

struct SnapshotListView: View {
    @ObservedObject var store: Store

    var body: some View {
        List {
            if store.snapshots.isEmpty {
                ContentUnavailableView(
                    "No snapshots yet",
                    systemImage: "calendar.badge.clock",
                    description: Text("When the week is done, use “Save week snapshot” on the main screen so you can verify hours against your paycheck.")
                )
            } else {
                ForEach(store.snapshots) { snap in
                    NavigationLink {
                        SnapshotDetailView(snap: snap)
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(weekLabel(snap.weekStart)).font(.headline)
                            Text("\(hrs(snap.totalHours)) hrs  ·  Gross \(money(snap.gross))  ·  Net \(money(snap.net))")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                }
                .onDelete { indexSet in
                    for i in indexSet {
                        store.deleteSnapshot(store.snapshots[i].id)
                    }
                }
            }
        }
        .navigationTitle("Previous weeks")
        .navigationBarTitleDisplayMode(.inline)
    }
}

struct SnapshotDetailView: View {
    let snap: WeekSnapshot

    func dateText(_ i: Int) -> String {
        let d = Calendar.current.date(byAdding: .day, value: i, to: snap.weekStart) ?? snap.weekStart
        return d.formatted(.dateTime.month(.abbreviated).day())
    }

    func detail(_ r: DayResult) -> String {
        guard r.total > 0 else { return "No hours entered" }
        var parts = ["\(hrs(r.total)) hrs"]
        if r.dbl > 0 { parts.append("\(hrs(r.dbl)) at \(snap.monMult)x") }
        if r.regular > 0 { parts.append("\(hrs(r.regular)) regular") }
        if r.over > 0 { parts.append("\(hrs(r.over)) at \(snap.otMult)x") }
        return parts.joined(separator: " | ")
    }

    func timeRange(_ a: Date?, _ b: Date?) -> String {
        guard let a, let b else { return "—" }
        let f = Date.FormatStyle(date: .omitted, time: .shortened)
        return "\(a.formatted(f)) – \(b.formatted(f))"
    }

    func runningBefore(_ i: Int) -> Double {
        snap.results.prefix(i).reduce(0) { $0 + $1.total }
    }

    func runningThrough(_ i: Int) -> Double {
        snap.results.prefix(i + 1).reduce(0) { $0 + $1.total }
    }

    var body: some View {
        List {
            Section {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Take-home (estimate)").font(.subheadline).foregroundStyle(.secondary)
                    Text(money(snap.net))
                        .font(.system(size: 36, weight: .heavy))
                        .foregroundStyle(.green)
                    Text("Gross \(money(snap.gross))  |  Taxes \(money(snap.taxes))  |  \(hrs(snap.totalHours)) hrs")
                        .font(.footnote)
                }
                .padding(.vertical, 4)
            }

            ForEach(0..<6, id: \.self) { i in
                let r = snap.results[i]
                let day = snap.days[i]
                Section {
                    HStack {
                        Text("Week so far")
                        Spacer()
                        Text("\(hrs(runningBefore(i))) hrs")
                            .monospacedDigit()
                    }
                    .foregroundStyle(.secondary)

                    HStack {
                        Text("Start at")
                        Spacer()
                        Text(timeOnly(day.dayStart)).monospacedDigit()
                    }
                    .foregroundStyle(day.dayStart != nil ? .primary : .secondary)

                    HStack {
                        Text("End at")
                        Spacer()
                        Text(timeOnly(day.dayEnd)).monospacedDigit()
                    }
                    .foregroundStyle(day.dayEnd != nil ? .primary : .secondary)

                    HStack {
                        Text("Day total")
                        Spacer()
                        Text("\(hrs(r.total)) hrs")
                            .fontWeight(.semibold)
                            .monospacedDigit()
                    }
                    .foregroundStyle(r.total > 0 ? .primary : .secondary)

                    HStack {
                        Text("1st shift").foregroundStyle(.secondary)
                        Spacer()
                        Text(timeRange(day.in1, day.out1)).monospacedDigit()
                    }
                    HStack {
                        Text("2nd shift").foregroundStyle(.secondary)
                        Spacer()
                        Text(timeRange(day.in2, day.out2)).monospacedDigit()
                    }

                    Text(detail(r)).font(.footnote).foregroundStyle(.secondary)

                    HStack {
                        Text("Running total")
                        Spacer()
                        Text("\(hrs(runningThrough(i))) hrs")
                            .fontWeight(.semibold)
                            .monospacedDigit()
                    }
                    .foregroundStyle(runningThrough(i) > 0 ? .primary : .secondary)
                } header: {
                    HStack {
                        Text("\(dayNames[i])  \(dateText(i))")
                        Spacer()
                        if r.total > 0 {
                            Text("\(hrs(r.total)) hrs")
                                .foregroundStyle(.secondary)
                                .fontWeight(.regular)
                        }
                        Text(money(r.pay)).fontWeight(.bold)
                    }
                    .font(.headline)
                    .textCase(nil)
                    .foregroundStyle(.primary)
                }
            }

            Section("Paycheck breakdown") {
                line("Gross pay", snap.gross)
                line("Federal income tax", snap.gross * snap.fedPct / 100)
                line("Social Security", snap.gross * snap.ssPct / 100)
                line("Medicare", snap.gross * snap.medPct / 100)
                line("Illinois income tax", snap.gross * snap.ilPct / 100)
                line("Total taxes", snap.taxes)
                HStack {
                    Text("Estimated take-home").fontWeight(.bold)
                    Spacer()
                    Text(money(snap.net)).fontWeight(.bold)
                }
            }

            Section("Rates used") {
                line("Hourly rate", snap.rate)
                HStack {
                    Text("OT rules")
                    Spacer()
                    Text("\(hrs(snap.singleLimit)) / \(hrs(snap.doubleLimit)) · \(snap.otMult)x · Mon \(snap.monMult)x")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle(weekLabel(snap.weekStart))
        .navigationBarTitleDisplayMode(.inline)
    }

    func line(_ label: String, _ v: Double) -> some View {
        HStack { Text(label); Spacer(); Text(money(v)) }
    }
}

struct NumRow: View {
    let label: String
    @Binding var value: Double
    var body: some View {
        HStack {
            Text(label)
            Spacer()
            TextField("0", value: $value, format: .number)
                .keyboardType(.decimalPad)
                .multilineTextAlignment(.trailing)
                .frame(width: 90)
        }
    }
}

struct SettingsView: View {
    @ObservedObject var store: Store

    var body: some View {
        Form {
            Section("Pay") {
                NumRow(label: "Hourly rate ($)", value: $store.settings.rate)
                DatePicker("Week starting (Monday)", selection: $store.settings.weekStart, displayedComponents: .date)
            }
            Section("Schedule") {
                Picker("OT pattern", selection: $store.settings.scheduleMode) {
                    ForEach(ScheduleMode.allCases) { mode in
                        Text(mode.title).tag(mode)
                    }
                }
                .onChange(of: store.settings.scheduleMode) { _, mode in
                    var s = store.settings
                    mode.applyDefaults(to: &s)
                    store.settings = s
                }
                Text(store.settings.scheduleMode.detail)
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section("Overtime rules") {
                NumRow(label: "Hours before OT, single shift", value: $store.settings.singleLimit)
                NumRow(label: "Hours before OT, double shift (total)", value: $store.settings.doubleLimit)
                NumRow(label: "Overtime multiplier", value: $store.settings.otMult)
                NumRow(label: "Monday multiplier (1st shift)", value: $store.settings.monMult)
            }
            Section("Tax rates (%)") {
                NumRow(label: "Illinois income tax", value: $store.settings.ilPct)
                NumRow(label: "Social Security", value: $store.settings.ssPct)
                NumRow(label: "Medicare", value: $store.settings.medPct)
                NumRow(label: "Federal withholding (estimate)", value: $store.settings.fedPct)
                NavigationLink("Calibrate from a paycheck…") {
                    CalibrateFromPaycheckView(store: store)
                }
            }
            Section("Deductions") {
                NumRow(label: "401(k) pre-tax %", value: $store.settings.k401Pct)
                NumRow(label: "Roth 401(k) %", value: $store.settings.rothPct)
                NumRow(label: "Stock purchase %", value: $store.settings.stockPct)
                NumRow(label: "Stock purchase $ / week", value: $store.settings.stockFlat)
                NumRow(label: "Dues / other $ / week", value: $store.settings.duesFlat)
            }
        }
        .navigationTitle("Settings")
    }
}

// MARK: - Calibrate taxes from a real paycheck

struct CalibrateFromPaycheckView: View {
    @ObservedObject var store: Store
    @Environment(\.dismiss) private var dismiss

    @State private var gross = 0.0
    @State private var federal = 0.0
    @State private var ss = 0.0
    @State private var medicare = 0.0
    @State private var illinois = 0.0
    @State private var k401 = 0.0
    @State private var roth = 0.0
    @State private var stock = 0.0
    @State private var dues = 0.0
    @State private var netFromStub = 0.0

    var body: some View {
        Form {
            Section {
                Text("Enter amounts from your earning statement. The app will set tax and deduction percentages so future estimates match.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
            Section("Earnings") {
                NumRow(label: "Gross pay", value: $gross)
                NumRow(label: "Net deposit (optional check)", value: $netFromStub)
            }
            Section("Taxes") {
                NumRow(label: "Federal W/H", value: $federal)
                NumRow(label: "Social Security (FICA)", value: $ss)
                NumRow(label: "Medicare", value: $medicare)
                NumRow(label: "Illinois W/H", value: $illinois)
            }
            Section("Deductions") {
                NumRow(label: "401(k) pre-tax", value: $k401)
                NumRow(label: "Roth 401(k)", value: $roth)
                NumRow(label: "Stock / ESPP", value: $stock)
                NumRow(label: "Union dues / other", value: $dues)
            }
            Section {
                Button("Apply to Settings") {
                    var s = store.settings
                    s.calibrate(
                        gross: gross,
                        federal: federal,
                        socialSecurity: ss,
                        medicare: medicare,
                        illinois: illinois,
                        k401: k401,
                        roth: roth,
                        stock: stock,
                        dues: dues
                    )
                    store.settings = s
                    dismiss()
                }
                .disabled(gross <= 0)
            } footer: {
                if gross > 0 {
                    Text("Will set Fed \(pct(federal, base: max(gross - k401, 0.01)))%, SS \(pct(ss, base: gross))%, Med \(pct(medicare, base: gross))%, IL \(pct(illinois, base: max(gross - k401, 0.01)))%, 401k \(pct(k401, base: gross))%, Roth \(pct(roth, base: gross))%.")
                        .font(.footnote)
                }
            }
        }
        .navigationTitle("From paycheck")
        .navigationBarTitleDisplayMode(.inline)
    }

    func pct(_ amount: Double, base: Double) -> String {
        guard base > 0 else { return "0" }
        return String(format: "%.2f", amount / base * 100)
    }
}

// MARK: - First-run / setup wizard

struct SetupWizardView: View {
    @ObservedObject var store: Store
    @Binding var isPresented: Bool
    @State private var step = 0

    var body: some View {
        Form {
            if step == 0 {
                Section("Hourly rate") {
                    NumRow(label: "Pay rate ($)", value: $store.settings.rate)
                    Text("From your earning statement, e.g. 25.27")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            } else if step == 1 {
                Section("Your schedule") {
                    ForEach(ScheduleMode.allCases) { mode in
                        Button {
                            var s = store.settings
                            s.scheduleMode = mode
                            mode.applyDefaults(to: &s)
                            store.settings = s
                        } label: {
                            HStack(alignment: .top) {
                                Image(systemName: store.settings.scheduleMode == mode ? "checkmark.circle.fill" : "circle")
                                    .foregroundStyle(store.settings.scheduleMode == mode ? .green : .secondary)
                                VStack(alignment: .leading, spacing: 4) {
                                    Text(mode.title).foregroundStyle(.primary)
                                    Text(mode.detail)
                                        .font(.footnote)
                                        .foregroundStyle(.secondary)
                                        .multilineTextAlignment(.leading)
                                }
                            }
                        }
                    }
                }
            } else {
                Section("Deductions (optional)") {
                    NumRow(label: "401(k) pre-tax %", value: $store.settings.k401Pct)
                    NumRow(label: "Roth 401(k) %", value: $store.settings.rothPct)
                    NumRow(label: "Stock purchase %", value: $store.settings.stockPct)
                    NumRow(label: "Stock $ / week", value: $store.settings.stockFlat)
                    NumRow(label: "Dues $ / week", value: $store.settings.duesFlat)
                    Text("You can fine-tune taxes later with “Calibrate from a paycheck” in Settings.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .navigationTitle(step == 0 ? "Setup" : step == 1 ? "Schedule" : "Deductions")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .cancellationAction) {
                Button("Skip") { finish() }
            }
            ToolbarItem(placement: .confirmationAction) {
                if step < 2 {
                    Button("Next") { step += 1 }
                } else {
                    Button("Done") { finish() }
                }
            }
        }
    }

    func finish() {
        store.settings.setupDone = true
        isPresented = false
    }
}
