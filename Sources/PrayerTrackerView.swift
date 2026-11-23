import SwiftUI
import LocalAuthentication

struct TrackerAutomaticAuthenticationGate {
    private(set) var hasAttempted = false

    mutating func beginIfNeeded() -> Bool {
        guard !hasAttempted else { return false }
        hasAttempted = true
        return true
    }

    mutating func reset() {
        hasAttempted = false
    }
}

struct TrackerFaceIDSettingsGrant {
    private(set) var isPending = false

    mutating func recordSuccess() {
        isPending = true
    }

    mutating func consume() -> Bool {
        guard isPending else { return false }
        isPending = false
        return true
    }

    mutating func clear() {
        isPending = false
    }
}

@MainActor
enum TrackerFaceIDAccessSession {
    private static var settingsGrant = TrackerFaceIDSettingsGrant()

    static var hasPendingSettingsAuthentication: Bool {
        settingsGrant.isPending
    }

    static func markSettingsAuthenticationSucceeded() {
        settingsGrant.recordSuccess()
    }

    static func consumeSettingsAuthentication() -> Bool {
        settingsGrant.consume()
    }

    static func clearPendingSettingsAuthentication() {
        settingsGrant.clear()
    }
}

public struct PrayerTrackerPage: View {
    @StateObject private var store: PrayerTrackerStore
    @EnvironmentObject private var prayerViewModel: PrayerViewModel
    @Environment(\.appAccent) private var accent
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("app.language") private var language = "en"
    @AppStorage("prayerTracker.weeklyGoal.v1") private var weeklyGoal = 5
    @AppStorage("prayerTracker.faceIDLockEnabled.v1") private var faceIDLockEnabled = false
    @State private var editorDay = Date()
    @State private var selectedDay = Date()
    @State private var hasInitializedSelection = false
    @State private var displayedMonth = Date()
    @State private var displayedYear = Calendar.current.component(.year, from: Date())
    @State private var statsScope = PrayerTrackerStatsPeriod.day
    @State private var showingHistory = false
    @State private var isAuthenticated = false
    @State private var hasAuthenticatedThisPresentation = false
    @State private var isAuthenticating = false
    @State private var authenticationMessage: String?
    @State private var automaticAuthenticationGate = TrackerAutomaticAuthenticationGate()

    public init(store: PrayerTrackerStore = PrayerTrackerStore(calendar: PrayerTrackerPage.selectedCityCalendar(), enableICloudSync: UserDefaults.standard.bool(forKey: PrayerTrackerStore.cloudSyncEnabledKey))) {
        _store = StateObject(wrappedValue: store)
    }

    public var body: some View {
        NavigationStack {
            Group {
                if faceIDLockEnabled && !isAuthenticated {
                    trackerPrivacyLock
                } else {
                    ScrollView(showsIndicators: false) {
                        VStack(alignment: .leading, spacing: 16) {
                            header
                            dayEditor
                            annualCalendar
                            monthCalendar()
                            selectedDayHistory
                            statsCard
                            goalCard
                            syncCard
                            reminderCard
                            historyButton
                        }
                        .padding(.horizontal, 18)
                        .padding(.vertical, 14)
                    }
                    .accessibilityIdentifier("prayer-tracker-scroll")
                    .background(Color(uiColor: .systemGroupedBackground))
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(t("Prayer tracker", "متابعة الصلاة"))
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showingHistory) { historySheet }
            .onAppear {
                if !hasInitializedSelection {
                    let cityCalendar = store.calendar
                    let today = cityCalendar.startOfDay(for: Date())
                    editorDay = today
                    selectedDay = today
                    displayedMonth = monthStart(today)
                    displayedYear = cityCalendar.component(.year, from: today)
                    hasInitializedSelection = true
                }
                if faceIDLockEnabled {
                    if TrackerFaceIDAccessSession.consumeSettingsAuthentication() {
                        hasAuthenticatedThisPresentation = true
                        isAuthenticated = true
                        authenticationMessage = nil
                        automaticAuthenticationGate.reset()
                    } else if hasAuthenticatedThisPresentation {
                        isAuthenticated = true
                    } else {
                        isAuthenticated = false
                        if automaticAuthenticationGate.beginIfNeeded() {
                            Task { await authenticateTracker() }
                        }
                    }
                } else {
                    hasAuthenticatedThisPresentation = false
                    isAuthenticated = true
                    automaticAuthenticationGate.reset()
                }
            }
            .onChange(of: faceIDLockEnabled) { enabled in
                if enabled {
                    authenticationMessage = nil
                    if TrackerFaceIDAccessSession.hasPendingSettingsAuthentication {
                        hasAuthenticatedThisPresentation = true
                        isAuthenticated = true
                        automaticAuthenticationGate.reset()
                    } else {
                        hasAuthenticatedThisPresentation = false
                        isAuthenticated = false
                        if automaticAuthenticationGate.beginIfNeeded() {
                            Task { await authenticateTracker() }
                        }
                    }
                } else {
                    TrackerFaceIDAccessSession.clearPendingSettingsAuthentication()
                    hasAuthenticatedThisPresentation = false
                    isAuthenticated = true
                    authenticationMessage = nil
                    automaticAuthenticationGate.reset()
                }
            }
            .onChange(of: scenePhase) { phase in
                if phase != .active, faceIDLockEnabled {
                    TrackerFaceIDAccessSession.clearPendingSettingsAuthentication()
                    hasAuthenticatedThisPresentation = false
                    isAuthenticated = false
                    authenticationMessage = nil
                    automaticAuthenticationGate.reset()
                }
            }
            .onDisappear {
                if faceIDLockEnabled {
                    TrackerFaceIDAccessSession.clearPendingSettingsAuthentication()
                    hasAuthenticatedThisPresentation = false
                    isAuthenticated = false
                    authenticationMessage = nil
                    automaticAuthenticationGate.reset()
                }
            }
        }
    }

    private var trackerPrivacyLock: some View {
        VStack(spacing: 15) {
            Image(systemName: "faceid")
                .font(.system(size: 42, weight: .medium))
                .foregroundStyle(accent)
            Text(t("Prayer Tracker is locked", "سجل الصلاة مقفل"))
                .font(.title3.weight(.semibold))
                .foregroundStyle(.primary)
            Text(authenticationMessage ?? t("Unlock to view your private prayer history. Face ID is used when available, with your device passcode as a fallback.", "افتح القفل لعرض سجل صلواتك الخاص. يُستخدم Face ID عند توفره، مع رمز دخول الجهاز كخيار بديل."))
                .font(.subheadline)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
            Button {
                Task { await authenticateTracker() }
            } label: {
                if isAuthenticating {
                    ProgressView().tint(.white)
                } else {
                    Label(t("Unlock with Face ID", "فتح باستخدام Face ID"), systemImage: "faceid")
                        .font(.subheadline.weight(.semibold))
                }
            }
            .buttonStyle(.borderedProminent)
            .tint(accent)
            .disabled(isAuthenticating)
            .accessibilityIdentifier("tracker-unlock-face-id")
        }
        .padding(24)
        .frame(maxWidth: 420)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(uiColor: .systemGroupedBackground))
        .accessibilityIdentifier("tracker-privacy-lock")
    }

    @MainActor
    private func authenticateTracker() async {
        guard faceIDLockEnabled else { isAuthenticated = true; return }
        guard !isAuthenticating else { return }
        isAuthenticating = true
        authenticationMessage = nil
        let context = LAContext()
        context.localizedCancelTitle = t("Cancel", "إلغاء")
        var policyError: NSError?
        guard context.canEvaluatePolicy(.deviceOwnerAuthentication, error: &policyError) else {
            authenticationMessage = t("Set up Face ID or a device passcode in iPhone Settings to use this lock.", "أعد إعداد Face ID أو رمز دخول الجهاز من إعدادات iPhone لاستخدام هذا القفل.")
            isAuthenticating = false
            return
        }
        do {
            let success = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: t("Unlock your private prayer history", "افتح سجل صلواتك الخاص")
            )
            isAuthenticated = success
            hasAuthenticatedThisPresentation = success
            if success {
                automaticAuthenticationGate.reset()
            }
        } catch {
            authenticationMessage = t("Authentication was not completed. Try again to open your prayer history.", "لم يكتمل التحقق. حاول مجددًا لفتح سجل صلواتك.")
        }
        isAuthenticating = false
    }

    private var header: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 5) {
                    Text(t("A gentle record of your prayers", "سجل لطيف لصلواتك"))
                        .font(.title3.weight(.semibold))
                    Text(t("Your calendar follows the selected city's time zone.", "يتبع تقويمك المنطقة الزمنية للمدينة المختارة."))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Image(systemName: "checkmark.circle.fill")
                    .font(.title2)
                    .foregroundStyle(accent)
            }
            Text(prayerViewModel.city.localizedDisplayName(for: language))
                .font(.caption.weight(.medium))
                .foregroundStyle(accent)
        }
    }

    private var dayEditor: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Button { selectEditorDay(add(-1, to: editorDay)) } label: {
                    Image(systemName: "chevron.left")
                }
                .accessibilityLabel(t("Previous day", "اليوم السابق"))
                .accessibilityIdentifier("tracker-previous-day")
                .disabled(calendar.component(.year, from: editorDay) < currentCityYear || calendar.component(.year, from: add(-1, to: editorDay)) < currentCityYear)

                Spacer()
                VStack(spacing: 2) {
                    Text(dateText(editorDay))
                        .font(.headline)
                        .accessibilityIdentifier("tracker-editor-day-date")
                    Text(t("Choose a status for each prayer", "اختر حالة لكل صلاة"))
                        .font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()

                Button {
                    selectEditorDay(add(1, to: editorDay))
                } label: {
                    Image(systemName: "chevron.right")
                }
                .accessibilityLabel(t("Next day", "اليوم التالي"))
                .accessibilityIdentifier("tracker-next-day")
            }

            ForEach(PrayerTrackerPrayer.allCases) { prayer in
                prayerRow(prayer, status: store.record(for: editorDay).statuses[prayer] ?? .unrecorded)
            }

            if isFriday(editorDay) {
                fridayEditor
            }
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    @ViewBuilder
    private func prayerRow(_ prayer: PrayerTrackerPrayer, status: PrayerTrackerStatus) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol(for: prayer))
                .foregroundStyle(accent)
                .frame(width: 25)
            Text(AppLanguage.prayerName(prayer.rawValue))
                .font(.body.weight(.medium))
            Spacer(minLength: 4)

            if status.isRecorded {
                statusBadge(status, showsChevron: false)
                    .accessibilityIdentifier("tracker-saved-status-\(prayer.rawValue)")
                Menu {
                    prayerStatusOptions(prayer)
                } label: {
                    Image(systemName: "pencil")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(accent)
                        .frame(width: 32, height: 32)
                        .background(accent.opacity(0.13), in: Circle())
                }
                .accessibilityLabel(t("Edit \(AppLanguage.prayerName(prayer.rawValue))", "تعديل \(AppLanguage.prayerName(prayer.rawValue))"))
                .accessibilityIdentifier("tracker-edit-prayer-\(prayer.rawValue)")
            } else {
                Menu {
                    prayerStatusOptions(prayer)
                } label: {
                    statusBadge(status, showsChevron: true)
                }
                .accessibilityLabel(t("Choose \(AppLanguage.prayerName(prayer.rawValue)) status", "اختيار حالة \(AppLanguage.prayerName(prayer.rawValue))"))
                .accessibilityIdentifier("tracker-status-\(prayer.rawValue)")
            }
        }
        .padding(.vertical, 4)
    }

    private func prayerStatusOptions(_ prayer: PrayerTrackerPrayer) -> some View {
        ForEach(PrayerTrackerStatus.allCases, id: \.self) { option in
            Button {
                updatePrayerStatus(option, for: prayer)
            } label: {
                Label(statusText(option), systemImage: statusSymbol(option))
                    .foregroundStyle(statusColor(option))
            }
            .accessibilityIdentifier("tracker-status-option-\(prayer.rawValue)-\(option.rawValue)")
        }
    }

    private func statusBadge(_ status: PrayerTrackerStatus, showsChevron: Bool) -> some View {
        HStack(spacing: 6) {
            Image(systemName: statusSymbol(status)).font(.caption.weight(.semibold))
            Text(statusText(status)).font(.subheadline.weight(.semibold))
            if showsChevron {
                Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
            }
        }
        .foregroundStyle(statusColor(status))
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(statusColor(status).opacity(0.13), in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(statusText(status))
        .accessibilityValue(statusText(status))
    }

    private func updatePrayerStatus(_ status: PrayerTrackerStatus, for prayer: PrayerTrackerPrayer) {
        let record = store.record(for: editorDay)
        var statuses = record.statuses
        statuses[prayer] = status
        store.saveDay(statuses: statuses, jumuahPrayed: record.jumuahPrayed, mosque: record.mosque, on: editorDay)
    }

    private func selectEditorDay(_ day: Date) {
        guard calendar.component(.year, from: day) >= currentCityYear else { return }
        editorDay = calendar.startOfDay(for: day)
    }

    private func selectDay(_ day: Date) {
        guard calendar.component(.year, from: day) >= currentCityYear else { return }
        selectedDay = calendar.startOfDay(for: day)
        statsScope = .day
        displayedMonth = monthStart(selectedDay)
        displayedYear = calendar.component(.year, from: selectedDay)
    }

    private func selectHistoricalRecord(_ day: Date) {
        selectedDay = calendar.startOfDay(for: day)
        statsScope = .day
        if calendar.component(.year, from: selectedDay) >= currentCityYear {
            displayedMonth = monthStart(selectedDay)
            displayedYear = calendar.component(.year, from: selectedDay)
        }
    }

    private func fridaySummary(for day: Date, idPrefix: String) -> some View {
        let record = store.record(for: day)
        return VStack(alignment: .leading, spacing: 9) {
            Divider().padding(.vertical, 2)
            Label(t("Friday · Jumu'ah", "الجمعة · صلاة الجمعة"), systemImage: "moon.stars.fill")
                .font(.headline).foregroundStyle(accent)
            triSummaryRow(
                title: t("Did you pray Jumu'ah?", "هل صليت الجمعة؟"),
                value: record.jumuahPrayed,
                identifier: "\(idPrefix)-friday-prayed-status"
            )
            if record.jumuahPrayed == .yes {
                triSummaryRow(
                    title: t("Was it at a mosque?", "هل صليتها في مسجد؟"),
                    value: record.mosque,
                    identifier: "\(idPrefix)-friday-mosque-status"
                )
            }
        }
    }

    private var selectedDayHistory: some View {
        let record = store.record(for: selectedDay)
        return VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .firstTextBaseline) {
                Text(t("History for selected date", "سجل التاريخ المحدد"))
                    .font(.headline)
                Spacer()
                Text(dateText(selectedDay))
                    .font(.caption.weight(.medium))
                    .foregroundStyle(accent)
                    .accessibilityIdentifier("tracker-history-selected-date")
            }
            ForEach(PrayerTrackerPrayer.allCases) { prayer in
                historyPrayerRow(prayer, status: record.statuses[prayer] ?? .unrecorded)
            }
            if isFriday(selectedDay) {
                fridaySummary(for: selectedDay, idPrefix: "tracker-history")
            }
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func historyPrayerRow(_ prayer: PrayerTrackerPrayer, status: PrayerTrackerStatus) -> some View {
        HStack(spacing: 12) {
            Image(systemName: symbol(for: prayer))
                .foregroundStyle(accent)
                .frame(width: 25)
            Text(AppLanguage.prayerName(prayer.rawValue))
                .font(.body.weight(.medium))
            Spacer(minLength: 4)
            statusBadge(status, showsChevron: false)
                .accessibilityIdentifier("tracker-history-status-\(prayer.rawValue)")
        }
        .padding(.vertical, 4)
    }

    private var fridayEditor: some View {
        let record = store.record(for: editorDay)
        return VStack(alignment: .leading, spacing: 10) {
            Divider().padding(.vertical, 2)
            Label(t("Friday · Jumu'ah", "الجمعة · صلاة الجمعة"), systemImage: "moon.stars.fill")
                .font(.headline).foregroundStyle(accent)
            triChoiceRow(
                title: t("Did you pray Jumu'ah?", "هل صليت الجمعة؟"),
                value: record.jumuahPrayed,
                identifier: "tracker-friday-prayed-picker",
                valueIdentifier: "tracker-editor-friday-prayed-status",
                onChange: updateFridayPrayed
            )
            if record.jumuahPrayed == .yes {
                triChoiceRow(
                    title: t("Was it at a mosque?", "هل صليتها في مسجد؟"),
                    value: record.mosque,
                    identifier: "tracker-friday-mosque-picker",
                    valueIdentifier: "tracker-editor-friday-mosque-status",
                    onChange: updateFridayMosque
                )
            }
            Text(t("Unrecorded Friday answers are not counted as No.", "الإجابات غير المسجلة يوم الجمعة لا تُحسب كـ لا."))
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func triChoiceRow(
        title: String,
        value: PrayerTrackerTriState,
        identifier: String,
        valueIdentifier: String,
        onChange: @escaping (PrayerTrackerTriState) -> Void
    ) -> some View {
        HStack {
            Text(title).font(.subheadline)
            Spacer()
            if value == .unrecorded {
                Menu {
                    triStatusOptions(onChange)
                } label: {
                    HStack(spacing: 5) {
                        Text(triText(value))
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 9, weight: .semibold))
                    }
                    .foregroundStyle(triColor(value))
                }
                .accessibilityIdentifier(identifier)
            } else {
                Text(triText(value))
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(triColor(value))
                    .accessibilityIdentifier(valueIdentifier)
                Menu {
                    triStatusOptions(onChange)
                } label: {
                    Image(systemName: "pencil")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(accent)
                        .frame(width: 32, height: 32)
                        .background(accent.opacity(0.13), in: Circle())
                }
                .accessibilityLabel(t("Edit answer", "تعديل الإجابة"))
                .accessibilityIdentifier(identifier)
            }
        }
    }

    private func triStatusOptions(_ onChange: @escaping (PrayerTrackerTriState) -> Void) -> some View {
        ForEach(PrayerTrackerTriState.allCases, id: \.self) { option in
            Button {
                onChange(option)
            } label: {
                Text(triText(option)).foregroundStyle(triColor(option))
            }
        }
    }

    private func updateFridayPrayed(_ value: PrayerTrackerTriState) {
        let record = store.record(for: editorDay)
        let mosque = value == .yes ? record.mosque : .unrecorded
        store.saveDay(statuses: record.statuses, jumuahPrayed: value, mosque: mosque, on: editorDay)
    }

    private func updateFridayMosque(_ value: PrayerTrackerTriState) {
        let record = store.record(for: editorDay)
        store.saveDay(statuses: record.statuses, jumuahPrayed: record.jumuahPrayed, mosque: value, on: editorDay)
    }

    private func triSummaryRow(title: String, value: PrayerTrackerTriState, identifier: String) -> some View {
        HStack {
            Text(title).font(.subheadline)
            Spacer()
            Text(triText(value))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(triColor(value))
                .accessibilityIdentifier(identifier)
        }
    }

    private var annualCalendar: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(t("Annual calendar", "التقويم السنوي")).font(.headline)
                Spacer()
                Button { moveAnnualYear(-1) } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel(t("Previous year", "السنة السابقة"))
                    .accessibilityIdentifier("tracker-previous-year")
                    .disabled(displayedYear <= currentCityYear)
                Text(String(displayedYear))
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                    .accessibilityIdentifier("tracker-annual-year")
                Button { moveAnnualYear(1) } label: { Image(systemName: "chevron.right") }
                    .accessibilityLabel(t("Next year", "السنة التالية"))
                    .accessibilityIdentifier("tracker-next-year")
            }
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 145), spacing: 10)], spacing: 10) {
                ForEach(1...12, id: \.self) { month in
                    Button {
                        displayedMonth = yearDate(displayedYear, month: month)
                    } label: {
                        VStack(alignment: .leading, spacing: 7) {
                            Text(monthName(month)).font(.subheadline.weight(.semibold))
                            annualMonthGrid(month: month)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(10)
                        .background(calendarMonthIsSelected(month) ? accent.opacity(0.16) : Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
                    }
                    .buttonStyle(.plain)
                    .foregroundStyle(.primary)
                }
            }
            Text(t("Each month is selectable; days are shaded by recorded prayers.", "يمكن اختيار كل شهر؛ وتُظلل الأيام حسب الصلوات المسجلة."))
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func monthCalendar() -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(t("Monthly overview", "نظرة شهرية")).font(.headline)
                Spacer()
                Button { changeDisplayedMonth(by: -1) } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel(t("Previous month", "الشهر السابق"))
                    .accessibilityIdentifier("tracker-previous-month")
                    .disabled(previousMonthBelowCurrentYear)
                Text(monthText(displayedMonth))
                    .font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("tracker-monthly-month")
                Button { changeDisplayedMonth(by: 1) } label: { Image(systemName: "chevron.right") }
                    .accessibilityLabel(t("Next month", "الشهر التالي"))
                    .accessibilityIdentifier("tracker-next-month")
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 7) {
                ForEach(weekdaySymbols.indices, id: \.self) { index in
                    Text(weekdaySymbols[index]).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                }
                ForEach(monthDays.indices, id: \.self) { index in
                    if let day = monthDays[index] { dayCell(day) } else { Color.clear.frame(height: 36) }
                }
            }
            HStack(spacing: 7) {
                Text(t("Recorded prayers", "الصلوات المسجلة")).font(.caption).foregroundStyle(.secondary)
                ForEach(0...5, id: \.self) { level in Circle().fill(calendarColor(level)).frame(width: 10, height: 10) }
                Spacer()
                HStack(spacing: 5) {
                    RoundedRectangle(cornerRadius: 3)
                        .fill(Color.purple.opacity(0.13))
                        .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(Color.purple.opacity(0.55), lineWidth: 1))
                        .frame(width: 12, height: 12)
                    Text(t("Friday", "الجمعة")).font(.caption).foregroundStyle(.secondary)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(t("Friday dates are highlighted", "أيام الجمعة مميزة بلون مختلف"))
                .accessibilityIdentifier("tracker-friday-legend")
            }
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func dayCell(_ day: Date) -> some View {
        let count = store.record(for: day).recordedCount
        return Button { selectDay(day) } label: {
            VStack(spacing: 3) {
                Text(dayNumber(day)).font(.caption.weight(.semibold))
                Circle().fill(calendarColor(count)).frame(width: 8, height: 8)
            }
            .frame(maxWidth: .infinity).frame(height: 36)
            .background {
                if calendar.isDate(day, inSameDayAs: selectedDay) {
                    RoundedRectangle(cornerRadius: 8).fill(accent.opacity(0.22))
                } else if isFriday(day) {
                    RoundedRectangle(cornerRadius: 8).fill(Color.purple.opacity(0.13))
                } else {
                    RoundedRectangle(cornerRadius: 8).fill(Color.clear)
                }
            }
            .overlay {
                if isFriday(day) {
                    RoundedRectangle(cornerRadius: 8)
                        .strokeBorder(Color.purple.opacity(0.55), lineWidth: 1)
                }
            }
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .accessibilityLabel(dateText(day))
        .accessibilityValue(isFriday(day)
            ? t("\(count) of 5 prayers recorded · Friday", "\(count) من 5 صلوات مسجلة · الجمعة")
            : t("\(count) of 5 prayers recorded", "\(count) من 5 صلوات مسجلة"))
        .accessibilityIdentifier(dayAccessibilityIdentifier(day))
    }

    private var statsCard: some View {
        let range = statsScope.dateRange(containing: selectedDay, calendar: calendar)
        let stats = adherenceStats(from: range.start, through: range.end)
        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(t("Prayer statistics", "إحصاءات الصلاة")).font(.headline)
                Spacer()
            }
            Picker(t("Statistics period", "فترة الإحصاءات"), selection: $statsScope) {
                ForEach(PrayerTrackerStatsPeriod.allCases, id: \.self) { Text(scopeText($0)).tag($0) }
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("tracker-stats-period-picker")
            Text(rangeLabel(for: statsScope)).font(.caption).foregroundStyle(.secondary)
                .accessibilityIdentifier("tracker-stats-range")
            LazyVGrid(columns: Array(repeating: GridItem(.flexible()), count: 4), spacing: 12) {
                stat(t("On time", "في الوقت"), stats.onTime, .green)
                stat(t("Late", "متأخرة"), stats.late, .orange)
                stat(t("Not prayed", "لم تُصلَّ"), stats.notPrayed, .red)
                stat(t("Unrecorded", "غير مسجلة"), stats.unrecorded, .secondary)
            }
            HStack {
                Text(t("Recorded", "المسجلة")); Spacer(); Text("\(stats.recorded)/\(stats.total)").fontWeight(.semibold).foregroundStyle(accent)
            }.font(.caption)
            Text(t("Unrecorded is shown separately and is never counted as Not prayed.", "تظهر غير المسجلة بشكل منفصل ولا تُحسب أبدًا ضمن لم تُصلَّ."))
                .font(.caption2).foregroundStyle(.secondary)
            if stats.jumuahYes + stats.jumuahNo + stats.mosqueYes + stats.mosqueNo > 0 {
                Text(t("Friday: Jumu'ah yes \(stats.jumuahYes) · explicit no \(stats.jumuahNo) · mosque yes \(stats.mosqueYes) · mosque no \(stats.mosqueNo)", "الجمعة: نعم \(stats.jumuahYes) · لا صريحة \(stats.jumuahNo) · المسجد نعم \(stats.mosqueYes) · المسجد لا \(stats.mosqueNo)"))
                    .font(.caption).foregroundStyle(.secondary)
            }
        }
        .padding(16).background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func stat(_ title: String, _ value: Int, _ color: Color) -> some View {
        VStack(spacing: 4) {
            Text("\(value)").font(.title3.weight(.bold)).foregroundStyle(color)
            Text(title).font(.caption2).multilineTextAlignment(.center).foregroundStyle(.secondary)
        }
    }

    private var goalCard: some View {
        let result = store.weeklyImprovementGoal(currentWeek: Date(), target: weeklyGoal)
        return VStack(alignment: .leading, spacing: 10) {
            HStack { Text(t("Weekly improvement goal", "هدف التحسن الأسبوعي")).font(.headline); Spacer(); Stepper("\(weeklyGoal)", value: $weeklyGoal, in: 0...35).labelsHidden() }
            Text(t("Improve by \(result.current) recorded prayers vs last week · target \(weeklyGoal)", "تحسن بمقدار \(result.current) صلاة مسجلة مقارنة بالأسبوع الماضي · الهدف \(weeklyGoal)"))
                .font(.caption).foregroundStyle(.secondary)
            ProgressView(value: result.progress).tint(accent)
        }
        .padding(16).background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var syncCard: some View {
        VStack(alignment: .leading, spacing: 9) {
            Toggle(isOn: Binding(get: { store.cloudSyncEnabled }, set: { store.setCloudSyncEnabled($0) })) {
                Label(t("iCloud sync", "مزامنة iCloud"), systemImage: "icloud.fill").font(.headline)
            }.tint(accent)
            Text(t("iCloud sync requires a properly provisioned iCloud capability and a signed-in Apple account. Local tracking always works, even when iCloud is unavailable.", "تتطلب مزامنة iCloud إعداد قدرة iCloud بشكل صحيح وتسجيل الدخول إلى حساب Apple. يعمل التتبع المحلي دائمًا حتى عند عدم توفر iCloud."))
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(16).background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private var reminderCard: some View {
        let preferences = store.reminderPreferences
        return VStack(alignment: .leading, spacing: 11) {
            HStack {
                Label(t("Prayer reminders", "تذكيرات الصلاة"), systemImage: "bell.badge.fill").font(.headline)
                Spacer()
                Toggle("", isOn: Binding(get: { preferences.enabled }, set: { value in var next = preferences; next.enabled = value; store.updateReminderPreferences(next) })).labelsHidden().tint(accent)
            }
            Text(t("Only prayers still marked Unrecorded are eligible. Recording or marking Not prayed never happens automatically.", "فقط الصلوات التي ما زالت غير مسجلة مؤهلة للتذكير. لا يتم التسجيل أو اختيار لم تُصلَّ تلقائيًا."))
                .font(.caption).foregroundStyle(.secondary)
            reminderStepper(t("First reminder", "التذكير الأول"), value: Binding(get: { preferences.afterPrayerDelayMinutes }, set: { value in var next = preferences; next.afterPrayerDelayMinutes = value; store.updateReminderPreferences(next) }), suffix: " min", range: 1...180)
            reminderStepper(t("Repeat after", "التكرار بعد"), value: Binding(get: { preferences.repeatDelayMinutes }, set: { value in var next = preferences; next.repeatDelayMinutes = value; store.updateReminderPreferences(next) }), suffix: " min", range: 1...180)
            reminderStepper(t("End-of-day hour", "ساعة نهاية اليوم"), value: Binding(get: { preferences.endOfDayHour }, set: { value in var next = preferences; next.endOfDayHour = value; store.updateReminderPreferences(next) }), suffix: ":00", range: 0...23)
            Toggle(t("Sound", "الصوت"), isOn: Binding(get: { preferences.soundEnabled }, set: { value in var next = preferences; next.soundEnabled = value; store.updateReminderPreferences(next) })).tint(accent)
        }
        .padding(16).background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func reminderStepper(_ title: String, value: Binding<Int>, suffix: String, range: ClosedRange<Int>) -> some View {
        HStack { Text(title); Spacer(); Stepper("", value: value, in: range).labelsHidden(); Text("\(value.wrappedValue)\(suffix)").font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
    }

    private var historyButton: some View {
        Button { showingHistory = true } label: {
            Label(t("Edit history", "تحرير السجل"), systemImage: "clock.arrow.circlepath")
                .font(.subheadline.weight(.semibold)).frame(maxWidth: .infinity)
        }
        .buttonStyle(.bordered)
        .tint(accent)
    }

    private var historySheet: some View {
        NavigationStack {
            List {
                let savedRecords = store.records.values
                    .filter { $0.recordedCount > 0 || $0.jumuahPrayed != .unrecorded || $0.mosque != .unrecorded }
                    .sorted { $0.day > $1.day }
                if savedRecords.isEmpty {
                    Text(t("No history yet.", "لا يوجد سجل بعد.")).foregroundStyle(.secondary)
                } else {
                    ForEach(savedRecords) { record in
                        Button { selectHistoricalRecord(record.day); showingHistory = false } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(dateText(record.day))
                                    if isFriday(record.day) {
                                        Text(t("Friday · Jumu'ah \(triText(record.jumuahPrayed)) · mosque \(triText(record.mosque))", "الجمعة · الجمعة \(triText(record.jumuahPrayed)) · المسجد \(triText(record.mosque))"))
                                            .font(.caption).foregroundStyle(.secondary)
                                    }
                                }
                                Spacer()
                                Text("\(record.recordedCount)/5").foregroundStyle(accent)
                            }
                        }
                        .foregroundStyle(.primary)
                    }
                }
            }
            .navigationTitle(t("History", "السجل"))
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(t("Done", "تم")) { showingHistory = false } } }
        }
    }

    private var calendar: Calendar { store.calendar }
    private var currentCityYear: Int { calendar.component(.year, from: Date()) }
    private var previousMonthBelowCurrentYear: Bool {
        guard let previous = calendar.date(byAdding: .month, value: -1, to: displayedMonth) else { return true }
        return calendar.component(.year, from: previous) < currentCityYear
    }
    private var weekdaySymbols: [String] {
        let symbols = calendar.shortStandaloneWeekdaySymbols
        let start = max(0, calendar.firstWeekday - 1)
        return Array(symbols[start...]) + Array(symbols[..<start])
    }
    private var monthDays: [Date?] {
        guard let range = calendar.range(of: .day, in: .month, for: displayedMonth),
              let first = calendar.date(from: calendar.dateComponents([.year, .month], from: displayedMonth)) else { return [] }
        let offset = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        return Array(repeating: nil, count: offset) + range.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: first) }.map(Optional.some)
    }
    private func calendarColor(_ count: Int) -> Color {
        count == 0 ? .secondary.opacity(0.16) : accent.opacity(0.18 + Double(min(count, 5)) * 0.14)
    }

    @ViewBuilder
    private func annualMonthGrid(month: Int) -> some View {
        let days = annualMonthDays(month)
        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 2) {
            ForEach(days.indices, id: \.self) { index in
                if let day = days[index] {
                    Text(dayNumber(day))
                        .font(.system(size: 8, weight: .medium, design: .rounded))
                        .frame(maxWidth: .infinity).frame(height: 14)
                        .background(calendarColor(store.record(for: day).recordedCount), in: RoundedRectangle(cornerRadius: 2))
                } else {
                    Color.clear.frame(height: 14)
                }
            }
        }
    }

    private func annualMonthDays(_ month: Int) -> [Date?] {
        let first = yearDate(displayedYear, month: month)
        guard let range = calendar.range(of: .day, in: .month, for: first) else { return [] }
        let offset = (calendar.component(.weekday, from: first) - calendar.firstWeekday + 7) % 7
        return Array(repeating: nil, count: offset) + range.compactMap { calendar.date(byAdding: .day, value: $0 - 1, to: first) }.map(Optional.some)
    }

    private func calendarMonthIsSelected(_ month: Int) -> Bool {
        calendar.component(.year, from: displayedMonth) == displayedYear && calendar.component(.month, from: displayedMonth) == month
    }

    private func moveAnnualYear(_ delta: Int) {
        let nextYear = max(currentCityYear, displayedYear + delta)
        guard nextYear != displayedYear else { return }
        let month = calendar.component(.month, from: displayedMonth)
        displayedYear = nextYear
        displayedMonth = yearDate(nextYear, month: month)
    }

    private func changeDisplayedMonth(by delta: Int) {
        guard let next = calendar.date(byAdding: .month, value: delta, to: displayedMonth) else { return }
        guard calendar.component(.year, from: next) >= currentCityYear else { return }
        displayedMonth = monthStart(next)
        displayedYear = calendar.component(.year, from: next)
    }

    private func isFriday(_ date: Date) -> Bool { calendar.component(.weekday, from: date) == 6 }
    private func add(_ value: Int, to date: Date, component: Calendar.Component = .day) -> Date { calendar.date(byAdding: component, value: value, to: date) ?? date }
    private func yearDate(_ year: Int, month: Int) -> Date { calendar.date(from: DateComponents(year: year, month: month, day: 1)) ?? Date() }
    private func monthStart(_ date: Date) -> Date { calendar.date(from: calendar.dateComponents([.year, .month], from: date)) ?? date }
    private func dayNumber(_ date: Date) -> String { String(calendar.component(.day, from: date)) }
    private func dayAccessibilityIdentifier(_ date: Date) -> String {
        let components = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "tracker-day-%04d-%02d-%02d", components.year ?? 0, components.month ?? 0, components.day ?? 0)
    }
    private func formattedDate(_ date: Date, dateFormat: String) -> String {
        let formatter = DateFormatter()
        formatter.calendar = calendar
        formatter.locale = Locale(identifier: language)
        formatter.timeZone = calendar.timeZone
        formatter.dateFormat = dateFormat
        return formatter.string(from: date)
    }
    private func monthName(_ month: Int) -> String { formattedDate(yearDate(displayedYear, month: month), dateFormat: "LLLL") }
    private func monthText(_ date: Date) -> String { formattedDate(date, dateFormat: "LLLL yyyy") }
    private func dateText(_ date: Date) -> String { formattedDate(date, dateFormat: "EEEE, MMM d, yyyy") }
    private func t(_ en: String, _ ar: String) -> String { language == "ar" ? ar : en }

    private func symbol(for prayer: PrayerTrackerPrayer) -> String {
        [.fajr: "sunrise.fill", .dhuhr: "sun.max.fill", .asr: "sun.haze.fill", .maghrib: "sunset.fill", .isha: "moon.fill"][prayer] ?? "circle.fill"
    }
    private func statusText(_ status: PrayerTrackerStatus) -> String {
        switch status {
        case .onTime: return t("On time", "في الوقت")
        case .late: return t("Late", "متأخرة")
        case .notPrayed: return t("Not prayed", "لم تُصلَّ")
        case .unrecorded: return t("Unrecorded", "غير مسجلة")
        }
    }
    private func statusSymbol(_ status: PrayerTrackerStatus) -> String {
        switch status {
        case .onTime: return "checkmark.circle.fill"
        case .late: return "clock.fill"
        case .notPrayed: return "xmark.circle.fill"
        case .unrecorded: return "minus.circle"
        }
    }
    private func statusColor(_ status: PrayerTrackerStatus) -> Color {
        switch status {
        case .onTime: return .green
        case .late: return .orange
        case .notPrayed: return .red
        case .unrecorded: return Color(uiColor: .secondaryLabel)
        }
    }
    private func triText(_ value: PrayerTrackerTriState) -> String {
        switch value {
        case .yes: return t("Yes", "نعم")
        case .no: return t("No", "لا")
        case .unrecorded: return t("Unrecorded", "غير مسجل")
        }
    }
    private func triColor(_ value: PrayerTrackerTriState) -> Color {
        switch value {
        case .yes: return .green
        case .no: return .red
        case .unrecorded: return Color(uiColor: .secondaryLabel)
        }
    }
    private func scopeText(_ scope: PrayerTrackerStatsPeriod) -> String {
        switch scope {
        case .day: return t("Day", "يوم")
        case .week: return t("Week", "أسبوع")
        case .month: return t("Month", "شهر")
        case .year: return t("Year", "سنة")
        }
    }
    private func rangeLabel(for scope: PrayerTrackerStatsPeriod) -> String {
        let range = scope.dateRange(containing: selectedDay, calendar: calendar)
        return "\(dateText(range.start)) – \(dateText(range.end))"
    }

    private func adherenceStats(from start: Date, through end: Date) -> (recorded: Int, total: Int, onTime: Int, late: Int, notPrayed: Int, unrecorded: Int, jumuahYes: Int, jumuahNo: Int, mosqueYes: Int, mosqueNo: Int) {
        let dayDifference = calendar.dateComponents([.day], from: calendar.startOfDay(for: start), to: calendar.startOfDay(for: end)).day ?? 0
        let days = max(1, dayDifference + 1)
        var onTime = 0, late = 0, notPrayed = 0, unrecorded = 0, jumuahYes = 0, jumuahNo = 0, mosqueYes = 0, mosqueNo = 0
        for offset in 0..<days {
            let day = add(offset, to: start)
            let record = store.record(for: day)
            for prayer in PrayerTrackerPrayer.allCases {
                switch record.statuses[prayer] ?? .unrecorded {
                case .onTime: onTime += 1
                case .late: late += 1
                case .notPrayed: notPrayed += 1
                case .unrecorded: unrecorded += 1
                }
            }
            if isFriday(day) {
                if record.jumuahPrayed == .yes { jumuahYes += 1 }
                if record.jumuahPrayed == .no { jumuahNo += 1 }
                if record.mosque == .yes { mosqueYes += 1 }
                if record.mosque == .no { mosqueNo += 1 }
            }
        }
        return (onTime + late + notPrayed, days * 5, onTime, late, notPrayed, unrecorded, jumuahYes, jumuahNo, mosqueYes, mosqueNo)
    }

    public static func selectedCityCalendar() -> Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = PrayerCityStore.load().timeZone
        return calendar
    }
}
