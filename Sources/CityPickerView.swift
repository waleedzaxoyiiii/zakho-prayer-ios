import SwiftUI
import WidgetKit

struct CityPickerView: View {
    @EnvironmentObject private var viewModel: PrayerViewModel
    @EnvironmentObject private var notificationManager: PrayerNotificationManager
    @Environment(\.dismiss) private var dismiss
    @AppStorage("app.language") private var appLanguage = "en"
    @State private var query = ""
    @State private var results: [PrayerCity] = []
    @State private var isSearching = false
    @State private var isLocating = false
    @State private var isSelecting = false
    @State private var errorMessage: String?
    @State private var locationError: String?
    private let searchService = CitySearchService()

    private var accent: Color { AppAccentColor.color(named: UserDefaults.standard.string(forKey: "app.accentColor") ?? AppAccentColor.gold.rawValue) }
    private var isArabic: Bool { appLanguage == "ar" }

    var body: some View {
        NavigationStack {
            List {
                Section(isArabic ? "تحديد تلقائي" : "Automatic location") {
                    Button {
                        Task { await useCurrentLocation() }
                    } label: {
                        HStack(spacing: 11) {
                            Image(systemName: "location.fill")
                                .foregroundStyle(accent)
                                .frame(width: 24)
                            Text(isArabic ? "استخدم موقعي الحالي" : "Use my current location")
                                .foregroundStyle(.primary)
                            Spacer()
                            if isLocating { ProgressView().controlSize(.small) }
                        }
                    }
                    .disabled(isLocating || isSelecting)
                    .accessibilityIdentifier("use-current-location")
                    if let locationError {
                        Text(locationError)
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    }
                    Text(isArabic ? "يُستخدم الموقع لتحديد المدينة والوقت المحلي وحساب الصلاة والطقس." : "Location identifies your city and local time and retrieves prayer and weather data.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section(isArabic ? "المدينة الحالية" : "Current city") {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(viewModel.city.displayName)
                            .font(.headline)
                        Text("\(viewModel.city.timeZoneIdentifier) · \(viewModel.city.coordinatesText)")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 3)
                }

                Section(isArabic ? "بحث عالمي" : "Search worldwide") {
                    HStack(spacing: 10) {
                        Image(systemName: "magnifyingglass").foregroundStyle(.secondary)
                        TextField(isArabic ? "اكتب اسم مدينة" : "Enter a city name", text: $query)
                            .textInputAutocapitalization(.words)
                            .autocorrectionDisabled()
                            .submitLabel(.search)
                            .accessibilityIdentifier("city-search-field")
                        if isSearching { ProgressView().controlSize(.small) }
                    }
                    if let errorMessage {
                        Text(errorMessage)
                            .font(.footnote)
                            .foregroundStyle(.orange)
                    } else if query.trimmingCharacters(in: .whitespacesAndNewlines).count < 2 {
                        Text(isArabic ? "ابحث عن أي مدينة في العالم، ثم اختر النتيجة مع الدولة والمنطقة الزمنية." : "Search any city worldwide, then choose a result with its country and time zone.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    } else if !isSearching && results.isEmpty {
                        Text(isArabic ? "لا توجد نتائج مطابقة." : "No matching cities found.")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                    }
                }

                if !results.isEmpty {
                    Section(isArabic ? "النتائج" : "Results") {
                        ForEach(results) { city in
                            Button {
                                Task { await choose(city) }
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: city.id == viewModel.city.id ? "checkmark.circle.fill" : "mappin.and.ellipse")
                                        .font(.system(size: 19))
                                        .foregroundStyle(city.id == viewModel.city.id ? accent : .secondary)
                                        .frame(width: 24)
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(city.displayName)
                                            .font(.body.weight(.semibold))
                                            .foregroundStyle(.primary)
                                        Text("\(city.timeZoneIdentifier) · \(city.coordinatesText)")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer(minLength: 8)
                                    if isSelecting { ProgressView().controlSize(.small) }
                                }
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                            .disabled(isSelecting)
                            .accessibilityIdentifier("city-result-\(city.id)")
                        }
                    }
                }
            }
            .navigationTitle(isArabic ? "اختيار المدينة" : "Choose a city")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button(isArabic ? "إلغاء" : "Cancel") { dismiss() }
                        .disabled(isSelecting)
                }
            }
        }
        .tint(accent)
        .environment(\.locale, Locale(identifier: appLanguage))
        .environment(\.layoutDirection, isArabic ? .rightToLeft : .leftToRight)
        .task(id: query) { await search(query) }
    }

    @MainActor
    private func search(_ value: String) async {
        let term = value.trimmingCharacters(in: .whitespacesAndNewlines)
        guard term.count >= 2 else {
            results = []
            errorMessage = nil
            isSearching = false
            return
        }
        isSearching = true
        errorMessage = nil
        do {
            try await Task.sleep(nanoseconds: 350_000_000)
            try Task.checkCancellation()
            let found = try await searchService.search(term, language: appLanguage)
            try Task.checkCancellation()
            results = found
        } catch is CancellationError {
            return
        } catch {
            results = []
            errorMessage = isArabic ? "تعذر البحث الآن. تحقق من الاتصال وحاول مجددًا." : "Search is unavailable right now. Check your connection and try again."
        }
        isSearching = false
    }

    @MainActor
    private func useCurrentLocation() async {
        guard !isLocating, !isSelecting else { return }
        isLocating = true
        locationError = nil
        do {
            let city = try await CurrentLocationCityService().resolve(language: appLanguage)
            isLocating = false
            await choose(city)
        } catch {
            isLocating = false
            locationError = isArabic
                ? "تعذر تحديد موقعك. يمكنك السماح بالموقع من إعدادات iPhone أو البحث عن مدينة يدويًا."
                : "Could not determine your location. Allow access in iPhone Settings or search for a city instead."
        }
    }

    @MainActor
    private func choose(_ city: PrayerCity) async {
        guard !isSelecting else { return }
        isSelecting = true
        errorMessage = nil
        if city.id == viewModel.city.id {
            dismiss()
            return
        }
        let saved = await viewModel.selectCity(city)
        guard saved else {
            errorMessage = isArabic ? "تعذر حفظ المدينة. أعد المحاولة." : "Could not save this city. Please try again."
            isSelecting = false
            return
        }
        await notificationManager.refreshScheduleIfEnabled()
        WidgetCenter.shared.reloadAllTimelines()
        dismiss()
    }
}
