import SwiftUI
import LocalAuthentication
import UniformTypeIdentifiers

public struct PrayerTrackerPage: View {
    @StateObject private var store: PrayerTrackerStore
    @EnvironmentObject private var prayerViewModel: PrayerViewModel
    @Environment(\.appAccent) private var accent
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("app.language") private var language = "en"
    @AppStorage("prayerTracker.weeklyGoal.v1") private var weeklyGoal = 5
    @AppStorage("prayerTracker.faceIDLockEnabled.v1") private var faceIDLockEnabled = false
    @State private var selectedDay = Date()
    @State private var displayedMonth = Date()
    @State private var displayedYear = Calendar.current.component(.year, from: Date())
    @State private var statsScope = PrayerTrackerStatsPeriod.week
    @State private var showingHistory = false
    @State private var isEditingDay = false
    @State private var draftStatuses: [PrayerTrackerPrayer: PrayerTrackerStatus] = [:]
    @State private var draftJumuah: PrayerTrackerTriState = .unrecorded
    @State private var draftMosque: PrayerTrackerTriState = .unrecorded
    @State private var isAuthenticated = false
    @State private var isAuthenticating = false
    @State private var authenticationMessage: String?
    @State private var showingBackupExporter = false
    @State private var showingBackupImporter = false
    @State private var backupDocument = PrayerTrackerBackupDocument()
    @State private var pendingRestoreData: Data?
    @State private var showingRestoreConfirmation = false
    @State private var showingBackupAlert = false
    @State private var backupAlertMessage = ""

    public init(store: PrayerTrackerStore = PrayerTrackerStore(calendar: PrayerTrackerPage.selectedCityCalendar(), enableICloudSync: UserDefaults.standard.bool(forKey: PrayerTrackerStore.cloudSyncEnabledKey))) {
        _store = StateObject(wrappedValue: store)
    }

    public var body: some View {
        NavigationStack {
            Group {
                if faceIDLockEnabled && !isAuthenticated {
                    trackerPrivacyLock
                } else {
                    ScrollViewReader { proxy in
                        ScrollView(showsIndicators: false) {
                            VStack(alignment: .leading, spacing: 16) {
                                header
                                dayEditor
                                    .id("tracker-selected-day-details")
                                statsCard
                                annualCalendar
                                monthCalendar(proxy: proxy)
                                goalCard
                                syncCard
                                backupPrivacyCard
                                reminderCard
                                historyButton
                            }
                            .padding(.horizontal, 18)
                            .padding(.vertical, 14)
                        }
                        .accessibilityIdentifier("prayer-tracker-scroll")
                        .background(Color(uiColor: .systemGroupedBackground))
                        .onChange(of: selectedDay) { _ in
                            withAnimation(.easeInOut(duration: 0.24)) {
                                proxy.scrollTo("tracker-selected-day-details", anchor: .top)
                            }
                        }
                    }
                }
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle(t("Prayer tracker", "متابعة الصلاة"))
            .navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented: $showingHistory) { historySheet }
            .onAppear {
                let cityCalendar = store.calendar
                let today = cityCalendar.startOfDay(for: Date())
                selectedDay = today
                displayedMonth = monthStart(today)
                displayedYear = cityCalendar.component(.year, from: today)
                if faceIDLockEnabled {
                    isAuthenticated = false
                    Task { await authenticateTracker() }
                } else {
                    isAuthenticated = true
                }
            }
            .onChange(of: faceIDLockEnabled) { enabled in
                if enabled {
                    isAuthenticated = false
                    Task { await authenticateTracker() }
                } else {
                    isAuthenticated = true
                    authenticationMessage = nil
                }
            }
            .onChange(of: scenePhase) { phase in
                if phase != .active, faceIDLockEnabled {
                    isAuthenticated = false
                    authenticationMessage = nil
                }
            }
            .fileExporter(
                isPresented: $showingBackupExporter,
                document: backupDocument,
                contentType: .json,
                defaultFilename: "ZakhoPrayer-Tracker-Backup"
            ) { result in
                switch result {
                case .success:
                    showBackupMessage(t("Backup saved. You can choose iCloud Drive in Files for off-device storage.", "تم حفظ النسخة. يمكنك اختيار iCloud Drive في تطبيق الملفات لحفظها خارج الجهاز."))
                case .failure(let error):
                    showBackupMessage(t("Could not save the tracker backup: \(error.localizedDescription)", "تعذر حفظ نسخة السجل: \(error.localizedDescription)"))
                }
            }
            .fileImporter(
                isPresented: $showingBackupImporter,
                allowedContentTypes: [.json],
                allowsMultipleSelection: false,
                onCompletion: handleBackupImport
            )
            .alert(t("Tracker backup", "نسخة سجل الصلاة"), isPresented: $showingBackupAlert) {
                Button(t("OK", "حسنًا"), role: .cancel) { }
            } message: {
                Text(backupAlertMessage)
            }
            .confirmationDialog(
                t("Restore tracker backup?", "استعادة نسخة سجل الصلاة؟"),
                isPresented: $showingRestoreConfirmation,
                titleVisibility: .visible
            ) {
                Button(t("Merge backup with this device", "دمج النسخة مع هذا الجهاز")) {
                    restorePendingBackup()
                }
                Button(t("Cancel", "إلغاء"), role: .cancel) { pendingRestoreData = nil }
            } message: {
                Text(t("Saved days are merged. Newer entries are kept, and nothing in local history is deleted.", "سيتم دمج الأيام المحفوظة مع الاحتفاظ بالأحدث، ولن يُحذف شيء من السجل المحلي."))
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
            isAuthenticated = try await context.evaluatePolicy(
                .deviceOwnerAuthentication,
                localizedReason: t("Unlock your private prayer history", "افتح سجل صلواتك الخاص")
            )
        } catch {
            authenticationMessage = t("Authentication was not completed. Try again to open your prayer history.", "لم يكتمل التحقق. حاول مجددًا لفتح سجل صلواتك.")
        }
        isAuthenticating = false
    }

    private func showBackupMessage(_ message: String) {
        backupAlertMessage = message
        showingBackupAlert = true
    }

    private func handleBackupImport(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let url = urls.first else { return }
            let hasScope = url.startAccessingSecurityScopedResource()
            defer { if hasScope { url.stopAccessingSecurityScopedResource() } }
            do {
                pendingRestoreData = try Data(contentsOf: url)
                showingRestoreConfirmation = true
            } catch {
                showBackupMessage(t("Could not read the selected backup: \(error.localizedDescription)", "تعذرت قراءة النسخة المحددة: \(error.localizedDescription)"))
            }
        case .failure(let error):
            showBackupMessage(t("Could not open the selected backup: \(error.localizedDescription)", "تعذر فتح النسخة المحددة: \(error.localizedDescription)"))
        }
    }

    private func restorePendingBackup() {
        guard let data = pendingRestoreData else { return }
        pendingRestoreData = nil
        do {
            let restored = try store.restoreBackup(from: data)
            showBackupMessage(restored == 0
                ? t("No newer records were found; your local history is unchanged.", "لم توجد سجلات أحدث؛ لم يتغير سجل جهازك.")
                : t("Restored \(restored) day record(s). Your local history remains saved on this device.", "تمت استعادة سجلات \(restored) يومًا. وما زال سجل جهازك محفوظًا محليًا."))
        } catch {
            showBackupMessage(t("This file could not be restored: \(error.localizedDescription)", "تعذرت استعادة هذا الملف: \(error.localizedDescription)"))
        }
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
                Button { selectDay(add(-1, to: selectedDay)) } label: {
                    Image(systemName: "chevron.left")
                }
                .accessibilityLabel(t("Previous day", "اليوم السابق"))
                .accessibilityIdentifier("tracker-previous-day")
                .disabled(isEditingDay || calendar.component(.year, from: selectedDay) < currentCityYear || calendar.component(.year, from: add(-1, to: selectedDay)) < currentCityYear)

                Spacer()
                VStack(spacing: 2) {
                    Text(dateText(selectedDay)).font(.headline)
                    Text(isEditingDay
                         ? t("Choose a color-coded status for each prayer", "اختر حالة ملوّنة لكل صلاة")
                         : t("Saved prayer statuses", "حالات الصلاة المحفوظة"))
                        .font(.caption2).foregroundStyle(.secondary)
                }
                Spacer()

                Button {
                    let next = add(1, to: selectedDay)
                    if calendar.component(.year, from: next) < currentCityYear {
                        selectHistoricalRecord(next)
                    } else {
                        selectDay(next)
                    }
                } label: {
                    Image(systemName: "chevron.right")
                }
                .accessibilityLabel(t("Next day", "اليوم التالي"))
                .accessibilityIdentifier("tracker-next-day")
                .disabled(isEditingDay)
            }

            HStack(spacing: 10) {
                if isEditingDay {
                    Button(t("Cancel", "إلغاء")) { isEditingDay = false }
                        .buttonStyle(.plain)
                        .foregroundStyle(.secondary)
                        .accessibilityIdentifier("tracker-cancel-edit")
                    Spacer(minLength: 0)
                    Button(action: saveDayDraft) {
                        Label(t("Save", "حفظ"), systemImage: "checkmark.circle.fill")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(accent)
                    .accessibilityIdentifier("tracker-save-day")
                } else {
                    Text(t("Tap Edit to update this day.", "اضغط تعديل لتحديث هذا اليوم."))
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                    Button(action: beginEditingDay) {
                        Label(t("Edit", "تعديل"), systemImage: "pencil")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .tint(accent)
                    .accessibilityIdentifier("tracker-edit-day")
                }
            }

            ForEach(PrayerTrackerPrayer.allCases) { prayer in
                prayerRow(prayer, status: isEditingDay ? (draftStatuses[prayer] ?? .unrecorded) : store.record(for: selectedDay).statuses[prayer] ?? .unrecorded)
            }

            if isFriday(selectedDay) {
                if isEditingDay {
                    fridayEditor
                } else {
                    fridaySummary
                }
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

            if isEditingDay {
                Menu {
                    ForEach(PrayerTrackerStatus.allCases, id: \.self) { option in
                        Button {
                            draftStatuses[prayer] = option
                        } label: {
                            Label(statusText(option), systemImage: statusSymbol(option))
                                .foregroundStyle(statusColor(option))
                        }
                        .accessibilityIdentifier("tracker-status-option-\(prayer.rawValue)-\(option.rawValue)")
                    }
                } label: {
                    statusBadge(status, showsChevron: true)
                }
                .accessibilityLabel(t("Change \(AppLanguage.prayerName(prayer.rawValue)) status", "تغيير حالة \(AppLanguage.prayerName(prayer.rawValue))"))
                .accessibilityIdentifier("tracker-status-\(prayer.rawValue)")
            } else {
                statusBadge(status, showsChevron: false)
                    .accessibilityIdentifier("tracker-saved-status-\(prayer.rawValue)")
            }
        }
        .padding(.vertical, 4)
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

    private func beginEditingDay() {
        let record = store.record(for: selectedDay)
        draftStatuses = record.statuses
        draftJumuah = record.jumuahPrayed
        draftMosque = record.mosque
        isEditingDay = true
    }

    private func saveDayDraft() {
        store.saveDay(statuses: draftStatuses, jumuahPrayed: draftJumuah, mosque: draftMosque, on: selectedDay)
        isEditingDay = false
    }

    private func selectDay(_ day: Date) {
        guard !isEditingDay else { return }
        guard calendar.component(.year, from: day) >= currentCityYear else { return }
        selectedDay = calendar.startOfDay(for: day)
        displayedMonth = monthStart(selectedDay)
        displayedYear = calendar.component(.year, from: selectedDay)
    }

    // Previously saved records stay editable without reopening past calendar years.
    private func selectHistoricalRecord(_ day: Date) {
        guard !isEditingDay else { return }
        selectedDay = calendar.startOfDay(for: day)
        if calendar.component(.year, from: day) >= currentCityYear {
            displayedMonth = monthStart(selectedDay)
            displayedYear = calendar.component(.year, from: selectedDay)
        }
    }

    private var fridaySummary: some View {
        VStack(alignment: .leading, spacing: 9) {
            Divider().padding(.vertical, 2)
            Label(t("Friday · Jumu'ah", "الجمعة · صلاة الجمعة"), systemImage: "moon.stars.fill")
                .font(.headline).foregroundStyle(accent)
            triSummaryRow(title: t("Jumu'ah prayed", "أُديت صلاة الجمعة"), value: store.record(for: selectedDay).jumuahPrayed)
            triSummaryRow(title: t("At a mosque", "في المسجد"), value: store.record(for: selectedDay).mosque)
        }
    }

    private var fridayEditor: some View {
        VStack(alignment: .leading, spacing: 10) {
            Divider().padding(.vertical, 2)
            Label(t("Friday · Jumu'ah", "الجمعة · صلاة الجمعة"), systemImage: "moon.stars.fill")
                .font(.headline).foregroundStyle(accent)
            triPicker(title: t("Jumu'ah prayed", "أُديت صلاة الجمعة"), value: Binding(get: { draftJumuah }, set: { draftJumuah = $0 }))
            triPicker(title: t("At a mosque", "في المسجد"), value: Binding(get: { draftMosque }, set: { draftMosque = $0 }))
            Text(t("Unrecorded Friday answers are not counted as No.", "الإجابات غير المسجلة يوم الجمعة لا تُحسب كـ لا."))
                .font(.caption2).foregroundStyle(.secondary)
        }
    }

    private func triPicker(title: String, value: Binding<PrayerTrackerTriState>) -> some View {
        HStack {
            Text(title)
            Spacer()
            Picker(title, selection: value) {
                ForEach(PrayerTrackerTriState.allCases, id: \.self) { Text(triText($0)).tag($0) }
            }
            .labelsHidden()
            .tint(accent)
        }
    }

    private func triSummaryRow(title: String, value: PrayerTrackerTriState) -> some View {
        HStack {
            Text(title).font(.subheadline)
            Spacer()
            Text(triText(value))
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(triColor(value))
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
                    .disabled(isEditingDay || displayedYear <= currentCityYear)
                Text(String(displayedYear))
                    .font(.subheadline.weight(.semibold)).monospacedDigit()
                    .accessibilityIdentifier("tracker-annual-year")
                Button { moveAnnualYear(1) } label: { Image(systemName: "chevron.right") }
                    .accessibilityLabel(t("Next year", "السنة التالية"))
                    .accessibilityIdentifier("tracker-next-year")
                    .disabled(isEditingDay)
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
                    .disabled(isEditingDay)
                }
            }
            Text(t("Each month is selectable; days are shaded by recorded prayers.", "يمكن اختيار كل شهر؛ وتُظلل الأيام حسب الصلوات المسجلة."))
                .font(.caption).foregroundStyle(.secondary)
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func monthCalendar(proxy: ScrollViewProxy) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text(t("Monthly overview", "نظرة شهرية")).font(.headline)
                Spacer()
                Button { changeDisplayedMonth(by: -1) } label: { Image(systemName: "chevron.left") }
                    .accessibilityLabel(t("Previous month", "الشهر السابق"))
                    .accessibilityIdentifier("tracker-previous-month")
                    .disabled(isEditingDay || previousMonthBelowCurrentYear)
                Text(monthText(displayedMonth))
                    .font(.subheadline.weight(.semibold))
                    .accessibilityIdentifier("tracker-monthly-month")
                Button { changeDisplayedMonth(by: 1) } label: { Image(systemName: "chevron.right") }
                    .accessibilityLabel(t("Next month", "الشهر التالي"))
                    .accessibilityIdentifier("tracker-next-month")
                    .disabled(isEditingDay)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 5), count: 7), spacing: 7) {
                ForEach(weekdaySymbols.indices, id: \.self) { index in
                    Text(weekdaySymbols[index]).font(.caption2.weight(.semibold)).foregroundStyle(.secondary)
                }
                ForEach(monthDays.indices, id: \.self) { index in
                    if let day = monthDays[index] { dayCell(day, proxy: proxy) } else { Color.clear.frame(height: 36) }
                }
            }
            HStack(spacing: 7) {
                Text(t("Recorded prayers", "الصلوات المسجلة")).font(.caption).foregroundStyle(.secondary)
                ForEach(0...5, id: \.self) { level in Circle().fill(calendarColor(level)).frame(width: 10, height: 10) }
                Spacer()
            }
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func dayCell(_ day: Date, proxy: ScrollViewProxy) -> some View {
        let count = store.record(for: day).recordedCount
        return Button { selectDay(day) } label: {
            VStack(spacing: 3) {
                Text(dayNumber(day)).font(.caption.weight(.semibold))
                Circle().fill(calendarColor(count)).frame(width: 8, height: 8)
            }
            .frame(maxWidth: .infinity).frame(height: 36)
            .background(calendar.isDate(day, inSameDayAs: selectedDay) ? accent.opacity(0.22) : .clear, in: RoundedRectangle(cornerRadius: 8))
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .disabled(isEditingDay)
        .accessibilityLabel(dateText(day))
        .accessibilityValue(t("\(count) of 5 prayers recorded", "\(count) من 5 صلوات مسجلة"))
        .accessibilityIdentifier(dayAccessibilityIdentifier(day))
        .simultaneousGesture(TapGesture().onEnded {
            withAnimation(.easeInOut(duration: 0.24)) {
                proxy.scrollTo("tracker-selected-day-details", anchor: .top)
            }
        })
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

    private var backupPrivacyCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            Toggle(isOn: $faceIDLockEnabled) {
                Label(t("Face ID lock", "قفل Face ID"), systemImage: "faceid")
                    .font(.headline)
            }
            .tint(accent)
            .accessibilityIdentifier("tracker-face-id-lock-toggle")

            Text(t("Protects only this Prayer Tracker and its history. Face ID is used when available; your device passcode is the fallback.", "يحمي سجل الصلاة وسجل الأيام فقط. يُستخدم Face ID عند توفره، ورمز دخول الجهاز هو البديل."))
                .font(.caption)
                .foregroundStyle(.secondary)

            Divider()

            Label(t("Backup & restore", "النسخ الاحتياطي والاستعادة"), systemImage: "externaldrive.badge.icloud")
                .font(.headline)
            Text(t("Export a JSON copy and choose iCloud Drive in Files to keep it off-device. Restore merges saved days without deleting newer local records; tracking itself always works offline.", "صدّر نسخة JSON واختر iCloud Drive في تطبيق الملفات لحفظها خارج الجهاز. تدمج الاستعادة الأيام من دون حذف السجلات المحلية الأحدث؛ ويستمر التتبع محليًا دون إنترنت."))
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 10) {
                Button(action: beginBackupExport) {
                    Label(t("Export backup", "تصدير نسخة"), systemImage: "square.and.arrow.up")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(accent)
                .accessibilityIdentifier("tracker-export-backup")

                Button { showingBackupImporter = true } label: {
                    Label(t("Restore", "استعادة"), systemImage: "square.and.arrow.down")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.bordered)
                .tint(accent)
                .accessibilityIdentifier("tracker-import-backup")
            }
        }
        .padding(16)
        .background(.background, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
    }

    private func beginBackupExport() {
        do {
            backupDocument = PrayerTrackerBackupDocument(data: try store.exportBackupData())
            showingBackupExporter = true
        } catch {
            showBackupMessage(t("Could not prepare the tracker backup: \(error.localizedDescription)", "تعذر إعداد نسخة سجل الصلاة: \(error.localizedDescription)"))
        }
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
        .disabled(isEditingDay)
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
        guard !isEditingDay else { return }
        let nextYear = max(currentCityYear, displayedYear + delta)
        guard nextYear != displayedYear else { return }
        let month = calendar.component(.month, from: displayedMonth)
        displayedYear = nextYear
        displayedMonth = yearDate(nextYear, month: month)
    }

    private func changeDisplayedMonth(by delta: Int) {
        guard !isEditingDay, let next = calendar.date(byAdding: .month, value: delta, to: displayedMonth) else { return }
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

private struct PrayerTrackerBackupDocument: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }

    var data: Data

    init(data: Data = Data()) {
        self.data = data
    }

    init(configuration: ReadConfiguration) throws {
        guard let data = configuration.file.regularFileContents else {
            throw CocoaError(.fileReadCorruptFile)
        }
        self.data = data
    }

    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper {
        FileWrapper(regularFileWithContents: data)
    }
}
