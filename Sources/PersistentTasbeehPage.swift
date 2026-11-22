import SwiftUI
import Foundation
import Combine

struct TasbeehItem: Identifiable, Codable, Hashable {
    let id: String
    let title: String
    let arabic: String
    let transliteration: String
    let meaning: String

    var displayTitle: String { AppLanguage.isArabic ? arabic : title }

    var displayMeaning: String {
        guard AppLanguage.isArabic else { return "\(transliteration) · \(meaning)" }
        switch id {
        case "subhanallah": return "تنزيه الله عن كل نقص"
        case "alhamdulillah": return "الثناء على الله وحمده"
        case "allahu-akbar": return "الله أعظم من كل شيء"
        case "astaghfirullah": return "أطلب مغفرة الله"
        case "la-ilaha-illa-allah": return "لا معبود بحق إلا الله"
        case "salawat": return "دعاء بالصلاة والبركة على النبي محمد"
        default: return arabic
        }
    }

    init(id: String, title: String, arabic: String, transliteration: String, meaning: String) {
        self.id = id
        self.title = title
        self.arabic = arabic
        self.transliteration = transliteration
        self.meaning = meaning
    }
}

struct TasbeehProgress: Codable, Equatable {
    let itemID: String
    var count: Int
    var target: Int

    var remaining: Int { max(target - count, 0) }
    var fraction: Double {
        guard target > 0 else { return 0 }
        return min(max(Double(count) / Double(target), 0), 1)
    }
}

enum TasbeehLibrary {
    static let items: [TasbeehItem] = [
        TasbeehItem(
            id: "subhanallah",
            title: "Subhan Allah",
            arabic: "سبحان الله",
            transliteration: "Subḥān Allāh",
            meaning: "Glory be to Allah"
        ),
        TasbeehItem(
            id: "alhamdulillah",
            title: "Alhamdulillah",
            arabic: "الحمد لله",
            transliteration: "Al-ḥamdu lillāh",
            meaning: "Praise be to Allah"
        ),
        TasbeehItem(
            id: "allahu-akbar",
            title: "Allahu Akbar",
            arabic: "الله أكبر",
            transliteration: "Allāhu akbar",
            meaning: "Allah is the Greatest"
        ),
        TasbeehItem(
            id: "astaghfirullah",
            title: "Astaghfirullah",
            arabic: "أستغفر الله",
            transliteration: "Astaghfirullāh",
            meaning: "I seek forgiveness from Allah"
        ),
        TasbeehItem(
            id: "la-ilaha-illa-allah",
            title: "La ilaha illa Allah",
            arabic: "لا إله إلا الله",
            transliteration: "Lā ilāha illā Allāh",
            meaning: "There is no deity but Allah"
        ),
        TasbeehItem(
            id: "salawat",
            title: "Salawat upon the Prophet",
            arabic: "اللهم صل على محمد",
            transliteration: "Allāhumma ṣalli ʿalā Muḥammad",
            meaning: "O Allah, bless Muhammad"
        )
    ]

    static func item(id: String) -> TasbeehItem? {
        items.first { $0.id == id }
    }
}

@MainActor
final class TasbeehCounterStore: ObservableObject {
    private static let recordsKey = "persistent.tasbeeh.records"
    private static let selectedItemKey = "persistent.tasbeeh.selected-item"
    private static let defaultTarget = 33
    private static let minimumTarget = 1
    private static let maximumTarget = 99_999
    private static let maximumCount = 999_999

    private let defaults: UserDefaults
    @Published private(set) var selectedItem: TasbeehItem?
    private var records: [String: TasbeehProgress]

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        var loadedStructuredRecords = false
        if let data = defaults.data(forKey: Self.recordsKey),
           let decoded = try? JSONDecoder().decode([String: TasbeehProgress].self, from: data) {
            records = decoded
            loadedStructuredRecords = true
        } else {
            records = [:]
        }

        if !loadedStructuredRecords {
            let legacyCount = min(max(defaults.integer(forKey: "tasbeeh.count"), 0), Self.maximumCount)
            let storedLegacyTarget = defaults.object(forKey: "tasbeeh.target") == nil
                ? Self.defaultTarget
                : defaults.integer(forKey: "tasbeeh.target")
            let legacyTarget = min(max(storedLegacyTarget, Self.minimumTarget), Self.maximumTarget)
            records[TasbeehLibrary.items[0].id] = TasbeehProgress(
                itemID: TasbeehLibrary.items[0].id,
                count: legacyCount,
                target: legacyTarget
            )
            persistRecords()
        }

        if let selectedID = defaults.string(forKey: Self.selectedItemKey) {
            selectedItem = TasbeehLibrary.item(id: selectedID)
        } else {
            selectedItem = nil
        }
    }

    func select(_ item: TasbeehItem) {
        selectedItem = item
        defaults.set(item.id, forKey: Self.selectedItemKey)
        ensureRecord(for: item)
    }

    func clearSelection() {
        selectedItem = nil
        defaults.removeObject(forKey: Self.selectedItemKey)
    }

    func increment() {
        guard let item = selectedItem else { return }
        var record = ensureRecord(for: item)
        record.count = min(record.count < Self.maximumCount ? record.count + 1 : Self.maximumCount, Self.maximumCount)
        records[item.id] = record
        persistRecords()
        objectWillChange.send()
    }

    func setTarget(_ target: Int) {
        guard let item = selectedItem else { return }
        var record = ensureRecord(for: item)
        record.target = min(max(target, Self.minimumTarget), Self.maximumTarget)
        records[item.id] = record
        persistRecords()
        objectWillChange.send()
    }

    func reset() {
        guard let item = selectedItem else { return }
        var record = ensureRecord(for: item)
        record.count = 0
        records[item.id] = record
        persistRecords()
        objectWillChange.send()
    }

    func progress(for item: TasbeehItem) -> TasbeehProgress {
        records[item.id] ?? TasbeehProgress(itemID: item.id, count: 0, target: Self.defaultTarget)
    }

    func progress(for itemID: String) -> TasbeehProgress {
        records[itemID] ?? TasbeehProgress(itemID: itemID, count: 0, target: Self.defaultTarget)
    }

    private func ensureRecord(for item: TasbeehItem) -> TasbeehProgress {
        if let record = records[item.id] { return record }
        let record = TasbeehProgress(itemID: item.id, count: 0, target: Self.defaultTarget)
        records[item.id] = record
        persistRecords()
        return record
    }

    private func persistRecords() {
        if let data = try? JSONEncoder().encode(records) {
            defaults.set(data, forKey: Self.recordsKey)
        }
    }
}

struct PersistentTasbeehPage: View {
    @Environment(\.appAccent) private var accent
    @StateObject private var store: TasbeehCounterStore
    @State private var navigationPath: [TasbeehItem]

    init(defaults: UserDefaults = .standard) {
        let store = TasbeehCounterStore(defaults: defaults)
        _store = StateObject(wrappedValue: store)
        _navigationPath = State(initialValue: store.selectedItem.map { [$0] } ?? [])
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            listScreen
                .navigationDestination(for: TasbeehItem.self) { item in
                    counterScreen(for: item)
                }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: navigationPath) { path in
            if let item = path.last {
                store.select(item)
            } else {
                store.clearSelection()
            }
        }
    }

    private var listScreen: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                pageHeader
                ForEach(TasbeehLibrary.items) { item in
                    let progress = store.progress(for: item)
                    NavigationLink(value: item) {
                        HStack(spacing: 13) {
                            VStack(alignment: .leading, spacing: 5) {
                                Text(item.displayTitle)
                                    .font(.system(size: 16, weight: .semibold, design: .rounded))
                                    .foregroundStyle(.primary)
                                if !AppLanguage.isArabic {
                                    Text(item.arabic)
                                        .font(.system(size: 22, weight: .regular))
                                        .foregroundStyle(.primary.opacity(0.94))
                                        .accessibilityIdentifier("tasbeeh-arabic-\(item.id)")
                                }
                                Text(item.displayMeaning)
                                    .font(.system(size: 11, weight: .medium, design: .rounded))
                                    .foregroundStyle(.primary.opacity(0.68))
                                    .multilineTextAlignment(.leading)
                            }
                            Spacer(minLength: 6)
                            VStack(alignment: .trailing, spacing: 5) {
                                if progress.count > 0 {
                                    Text("\(progress.count) / \(progress.target)")
                                        .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                                        .foregroundStyle(accent)
                                    Text("\(Int((progress.fraction * 100).rounded()))%")
                                        .font(.system(size: 10, weight: .medium, design: .rounded))
                                        .foregroundStyle(.primary.opacity(0.58))
                                } else {
                                    Image(systemName: "chevron.right")
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(.primary.opacity(0.5))
                                }
                            }
                        }
                        .padding(15)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
                        .lightModeReadableMaterial(in: RoundedRectangle(cornerRadius: 19, style: .continuous))
                        .overlay {
                            RoundedRectangle(cornerRadius: 19, style: .continuous)
                                .strokeBorder(.primary.opacity(0.13), lineWidth: 1)
                                .allowsHitTesting(false)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(AppLanguage.text(english: "Select \(item.title)", arabic: "اختيار \(item.arabic)"))
                    .accessibilityIdentifier(rowIdentifier(for: item))
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 16)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
    }

    private func counterScreen(for item: TasbeehItem) -> some View {
        let progress = store.progress(for: item)
        return ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                Button {
                    navigationPath.removeAll()
                } label: {
                    Label("All remembrances", systemImage: "chevron.left")
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary.opacity(0.82))
                }
                .accessibilityLabel("Back to remembrances list")
                .accessibilityIdentifier("tasbeeh-back-to-list")

                VStack(alignment: .leading, spacing: 4) {
                    Text(item.displayTitle)
                        .font(.system(size: 28, weight: .semibold, design: .rounded))
                        .foregroundStyle(.primary)
                    if !AppLanguage.isArabic {
                        Text(item.arabic)
                            .font(.system(size: 28))
                            .foregroundStyle(.primary.opacity(0.95))
                            .accessibilityIdentifier("tasbeeh-arabic-\(item.id)")
                    }
                    Text(item.displayMeaning)
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.primary.opacity(0.7))
                }

                VStack(spacing: 17) {
                    ZStack {
                        Circle().stroke(.primary.opacity(0.12), lineWidth: 10)
                        Circle()
                            .trim(from: 0, to: progress.fraction)
                            .stroke(accent, style: StrokeStyle(lineWidth: 10, lineCap: .round))
                            .rotationEffect(.degrees(-90))
                        VStack(spacing: 3) {
                            Text("\(progress.count)")
                                .font(.system(size: 52, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(.primary)
                                .contentTransition(.numericText())
                                .accessibilityIdentifier("tasbeeh-count")
                            Text(AppLanguage.text(english: "OF \(progress.target)", arabic: "من \(progress.target)"))
                                .font(.system(size: 10, weight: .bold, design: .rounded))
                                .tracking(1.5)
                                .foregroundStyle(.primary.opacity(0.62))
                                .accessibilityIdentifier("tasbeeh-target")
                        }
                    }
                    .frame(width: 220, height: 220)
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel(AppLanguage.text(english: "\(progress.count) of \(progress.target), \(Int((progress.fraction * 100).rounded())) percent complete", arabic: "\(progress.count) من \(progress.target)، اكتمل \(Int((progress.fraction * 100).rounded())) بالمئة"))
                    .accessibilityIdentifier("tasbeeh-progress")

                    Text(AppLanguage.text(english: "\(progress.remaining) remaining", arabic: "المتبقي \(progress.remaining)"))
                        .font(.system(size: 15, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.primary.opacity(0.78))
                        .accessibilityIdentifier("tasbeeh-remaining")

                    Button { store.increment() } label: {
                        Text("Tap to count")
                            .font(.system(size: 18, weight: .semibold, design: .rounded))
                            .foregroundStyle(Color(red: 0.10, green: 0.11, blue: 0.13))
                            .frame(maxWidth: .infinity)
                            .frame(height: 58)
                            .background(accent, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                    }
                    .accessibilityLabel("Increase tasbeeh count")
                    .accessibilityIdentifier("increase-tasbeeh-count")

                    targetControls(current: progress.target)

                    Button { store.reset() } label: {
                        Label("Reset count", systemImage: "arrow.counterclockwise")
                            .font(.system(size: 13, weight: .semibold, design: .rounded))
                            .foregroundStyle(.primary.opacity(0.8))
                    }
                    .accessibilityLabel("Reset tasbeeh count")
                    .accessibilityIdentifier("reset-tasbeeh-count")
                }
                .padding(19)
                .frame(maxWidth: .infinity)
                .lightModeReadableMaterial(in: RoundedRectangle(cornerRadius: 24, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(.primary.opacity(0.14), lineWidth: 1))
            }
            .padding(.horizontal, 20)
            .padding(.top, 8)
            .padding(.bottom, 16)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
    }

    private func targetControls(current: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Target")
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(.primary.opacity(0.7))
            HStack(spacing: 8) {
                targetButton(33, current: current, identifier: "tasbeeh-target-33")
                targetButton(100, current: current, identifier: "tasbeeh-target-100")
                targetButton(500, current: current, identifier: "tasbeeh-target-500")
            }
            CustomTargetEntry()
                .environmentObject(store)
        }
    }

    private func targetButton(_ value: Int, current: Int, identifier: String) -> some View {
        Button { store.setTarget(value) } label: {
            Text("\(value)")
                .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(current == value ? Color(red: 0.10, green: 0.11, blue: 0.13) : .primary.opacity(0.82))
                .frame(maxWidth: .infinity)
                .padding(.vertical, 10)
                .background(current == value ? accent : .primary.opacity(0.08), in: Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityLabel("Set target to \(value)")
        .accessibilityIdentifier(identifier)
    }

    private var pageHeader: some View {
        VStack(alignment: .leading, spacing: 5) {
            Text("Tasbeeh")
                .font(.system(size: 29, weight: .semibold, design: .rounded))
                .foregroundStyle(.primary)
            Text("Choose a remembrance to begin counting")
                .font(.system(size: 13, weight: .medium, design: .rounded))
                .foregroundStyle(.primary.opacity(0.7))
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
        .padding(.bottom, 3)
    }

    private func rowIdentifier(for item: TasbeehItem) -> String {
        "tasbeeh-select-\(item.id)"
    }
}

private struct CustomTargetEntry: View {
    @Environment(\.appAccent) private var accent
    @EnvironmentObject private var store: TasbeehCounterStore
    @State private var text = ""

    var body: some View {
        HStack(spacing: 8) {
            TextField("Custom target", text: $text)
                .keyboardType(.numberPad)
                .textFieldStyle(.plain)
                .font(.system(size: 14, weight: .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(.primary)
                .padding(.horizontal, 12)
                .frame(height: 40)
                .background(.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                .accessibilityLabel("Custom target")
                .accessibilityIdentifier("tasbeeh-custom-target")
            Button("Apply") {
                if let value = Int(text.trimmingCharacters(in: .whitespacesAndNewlines)) {
                    store.setTarget(value)
                    text = ""
                }
            }
            .font(.system(size: 13, weight: .semibold, design: .rounded))
            .foregroundStyle(Color(red: 0.10, green: 0.11, blue: 0.13))
            .padding(.horizontal, 14)
            .frame(height: 40)
            .background(accent, in: Capsule())
            .accessibilityLabel("Apply custom target")
            .accessibilityIdentifier("tasbeeh-apply-custom-target")
        }
    }
}
