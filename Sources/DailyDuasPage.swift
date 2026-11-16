import SwiftUI
import Combine
import Foundation

struct DailyDuasPage: View {
    @StateObject private var catalog = DailyDuaCatalog()
    @State private var selectedCategory: DailyDuaCategory = .all

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 14) {
                header
                categoryPicker

                if let dua = catalog.currentDua(for: selectedCategory) {
                    DailyDuaCard(dua: dua, isSaved: catalog.isSaved(dua)) {
                        catalog.toggleSaved(dua)
                    }
                    .id(dua.id)
                    .transition(.opacity.combined(with: .move(edge: .trailing)))
                } else if selectedCategory == .saved {
                    emptySavedState
                } else {
                    loadingState
                }

                if !catalog.filteredDuas(for: selectedCategory).isEmpty {
                    nextButton
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 10)
            .padding(.bottom, 24)
            .frame(maxWidth: 620)
            .frame(maxWidth: .infinity)
        }
        .task { await catalog.loadIfNeeded() }
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text("Daily duas")
                    .font(.system(size: 29, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                Text("A moment of remembrance, wherever you are")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.70))
            }
            Spacer(minLength: 4)
            Button {
                Task { await catalog.loadIfNeeded(force: true) }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 40, height: 40)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().strokeBorder(.white.opacity(0.14), lineWidth: 1))
            }
            .accessibilityLabel("Refresh dua library")
            .accessibilityIdentifier("daily-dua-refresh")
        }
        .padding(.top, 5)
    }

    private var categoryPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(DailyDuaCategory.allCases) { category in
                    Button {
                        withAnimation(.easeInOut(duration: 0.2)) {
                            selectedCategory = category
                            catalog.selectCategory(category)
                        }
                    } label: {
                        Text(category.title)
                            .font(.system(size: 12, weight: .semibold, design: .rounded))
                            .foregroundStyle(selectedCategory == category ? .black : .white.opacity(0.78))
                            .padding(.horizontal, 13)
                            .padding(.vertical, 9)
                            .background(selectedCategory == category ? Color(red: 1, green: 0.83, blue: 0.56) : .white.opacity(0.08), in: Capsule())
                            .overlay(Capsule().strokeBorder(.white.opacity(selectedCategory == category ? 0 : 0.14), lineWidth: 1))
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("daily-dua-category-\(category.rawValue)")
                    .accessibilityLabel(category.title)
                    .accessibilityAddTraits(selectedCategory == category ? .isSelected : [])
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var nextButton: some View {
        Button {
            withAnimation(.easeInOut(duration: 0.24)) {
                catalog.nextDua(for: selectedCategory)
            }
        } label: {
            Label("Next dua", systemImage: "shuffle")
                .font(.system(size: 14, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 13)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 17, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 17, style: .continuous).strokeBorder(.white.opacity(0.14), lineWidth: 1))
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("daily-dua-next")
    }

    private var emptySavedState: some View {
        VStack(spacing: 9) {
            Image(systemName: "bookmark")
                .font(.system(size: 24, weight: .medium))
                .foregroundStyle(Color(red: 1, green: 0.83, blue: 0.56))
            Text("No saved duas yet")
                .font(.system(size: 16, weight: .semibold, design: .rounded))
                .foregroundStyle(.white)
            Text("Tap the bookmark on a dua to keep it here.")
                .font(.system(size: 13, weight: .regular, design: .rounded))
                .foregroundStyle(.white.opacity(0.66))
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 42)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 22, style: .continuous).strokeBorder(.white.opacity(0.12), lineWidth: 1))
        .accessibilityIdentifier("daily-dua-empty-saved")
    }

    private var loadingState: some View {
        ProgressView()
            .tint(.white)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 70)
    }
}

private struct DailyDuaCard: View {
    let dua: DailyDua
    let isSaved: Bool
    let onSave: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top, spacing: 10) {
                Text(displayedTitle)
                    .font(.system(size: 17, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 8)
                Button(action: onSave) {
                    Image(systemName: isSaved ? "bookmark.fill" : "bookmark")
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundStyle(isSaved ? Color(red: 1, green: 0.83, blue: 0.56) : .white.opacity(0.74))
                        .frame(width: 34, height: 34)
                        .background(.white.opacity(0.08), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("daily-dua-save")
                .accessibilityLabel(isSaved ? "Remove from saved duas" : "Save dua")
            }

            Text(dua.arabic)
                .font(.system(size: 25, weight: .regular, design: .serif))
                .foregroundStyle(.white)
                .multilineTextAlignment(.trailing)
                .frame(maxWidth: .infinity, alignment: .trailing)
                .lineSpacing(9)
                .environment(\.layoutDirection, .rightToLeft)
                .accessibilityIdentifier("daily-dua-arabic")
                .accessibilityLabel("Arabic: \(dua.arabic)")

            Text(dua.translation)
                .font(.system(size: 15, weight: .regular, design: .rounded))
                .foregroundStyle(.white.opacity(0.86))
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityIdentifier("daily-dua-translation")

            if !dua.transliteration.isEmpty {
                Text(dua.transliteration)
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .italic()
                    .foregroundStyle(.white.opacity(0.58))
                    .fixedSize(horizontal: false, vertical: true)
            }

            Divider().overlay(.white.opacity(0.13))

            HStack(alignment: .top, spacing: 8) {
                Image(systemName: "text.book.closed")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(Color(red: 1, green: 0.83, blue: 0.56))
                    .padding(.top, 2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(dua.source)
                        .font(.system(size: 12, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white.opacity(0.83))
                    if let url = dua.sourceURL {
                        Link(dua.reference, destination: url)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(Color(red: 1, green: 0.83, blue: 0.56))
                            .underline()
                    } else {
                        Text(dua.reference)
                            .font(.system(size: 12, weight: .medium, design: .rounded))
                            .foregroundStyle(.white.opacity(0.66))
                    }
                }
                .accessibilityElement(children: .combine)
                .accessibilityIdentifier("daily-dua-source-reference")
                Spacer(minLength: 6)
                ShareLink(item: dua.shareText) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.white.opacity(0.76))
                        .frame(width: 32, height: 32)
                }
                .accessibilityLabel("Share dua")
            }
        }
        .padding(17)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: 23, style: .continuous).strokeBorder(.white.opacity(0.15), lineWidth: 1))
        .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
    }

    private var displayedTitle: String {
        if AppLanguage.isArabic {
            return dua.categories.first?.title ?? "دعاء"
        }
        return dua.title.isEmpty ? (dua.categories.first?.title ?? "Dua") : dua.title
    }
}

private enum DailyDuaCategory: String, CaseIterable, Identifiable, Codable {
    case all, morning, evening, afterPrayer = "after_prayer", sleep, knowledge, general, saved

    var id: String { rawValue }
    var title: String {
        switch self {
        case .all: return AppLanguage.text(english: "All", arabic: "الكل")
        case .morning: return AppLanguage.text(english: "Morning", arabic: "الصباح")
        case .evening: return AppLanguage.text(english: "Evening", arabic: "المساء")
        case .afterPrayer: return AppLanguage.text(english: "After prayer", arabic: "بعد الصلاة")
        case .sleep: return AppLanguage.text(english: "Sleep", arabic: "النوم")
        case .knowledge: return AppLanguage.text(english: "Knowledge", arabic: "العلم")
        case .general: return AppLanguage.text(english: "General", arabic: "عام")
        case .saved: return AppLanguage.text(english: "Saved", arabic: "المحفوظة")
        }
    }

    static func apiCategory(_ value: String?) -> DailyDuaCategory {
        switch value?.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "morning": return .morning
        case "evening": return .evening
        case "after_prayer", "after prayer", "after-prayer": return .afterPrayer
        case "sleep": return .sleep
        case "knowledge": return .knowledge
        default: return .general
        }
    }
}

private struct DailyDua: Identifiable, Codable, Equatable {
    let id: String
    let categories: [DailyDuaCategory]
    let title: String
    let arabic: String
    let transliteration: String
    let translation: String
    let source: String
    let reference: String
    let sourceURL: URL?

    var shareText: String {
        let link = sourceURL.map { "\n\($0.absoluteString)" } ?? ""
        return "\(arabic)\n\n\(translation)\n\n\(source) · \(reference)\(link)"
    }

    var dedupeKey: String {
        "\(source.normalizedDuaText)|\(reference.normalizedDuaText)"
    }
}

@MainActor
private final class DailyDuaCatalog: ObservableObject {
    @Published private(set) var duas: [DailyDua] = DailyDua.curated
    @Published private var savedIDs: Set<String> = []
    private var currentIDs: [String: String] = [:]
    private var lastSelectionIDs: [String: String] = [:]
    private var hasLoaded = false

    private let savedKey = "daily-duas.saved-ids"
    private let lastSelectionsKey = "daily-duas.last-selection-ids"
    private let cacheKey = "daily-duas.ummah-api-cache"
    private let endpoint = URL(string: "https://ummahapi.com/api/duas")!

    init() {
        savedIDs = Set(UserDefaults.standard.stringArray(forKey: savedKey) ?? [])
        lastSelectionIDs = UserDefaults.standard.dictionary(forKey: lastSelectionsKey) as? [String: String] ?? [:]
    }

    func loadIfNeeded(force: Bool = false) async {
        if force { hasLoaded = false }
        guard !hasLoaded else { return }
        hasLoaded = true
        if let cached = loadCache() { merge(cached) }

        do {
            var request = URLRequest(url: endpoint)
            request.timeoutInterval = 10
            request.cachePolicy = .reloadIgnoringLocalCacheData
            let (data, response) = try await URLSession.shared.data(for: request)
            guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return }
            let apiDuas = try parseAPI(data)
            guard !apiDuas.isEmpty else { return }
            UserDefaults.standard.set(data, forKey: cacheKey)
            merge(apiDuas)
        } catch {
            // Curated records and any valid cache remain available offline.
        }
    }

    func filteredDuas(for category: DailyDuaCategory) -> [DailyDua] {
        switch category {
        case .all: return duas
        case .saved: return duas.filter { savedIDs.contains($0.id) }
        default: return duas.filter { $0.categories.contains(category) }
        }
    }

    func currentDua(for category: DailyDuaCategory) -> DailyDua? {
        let candidates = filteredDuas(for: category)
        guard !candidates.isEmpty else { return nil }
        if let id = currentIDs[category.rawValue], let current = candidates.first(where: { $0.id == id }) { return current }
        let previous = lastSelectionIDs[category.rawValue]
        let freshCandidates = candidates.filter { $0.id != previous }
        let selected = (freshCandidates.isEmpty ? candidates : freshCandidates).randomElement() ?? candidates[0]
        currentIDs[category.rawValue] = selected.id
        lastSelectionIDs[category.rawValue] = selected.id
        UserDefaults.standard.set(lastSelectionIDs, forKey: lastSelectionsKey)
        return selected
    }

    func nextDua(for category: DailyDuaCategory) {
        let candidates = filteredDuas(for: category)
        guard candidates.count > 1 else { return }
        let previous = currentIDs[category.rawValue]
        let choices = candidates.filter { $0.id != previous }
        let selectedID = choices.randomElement()?.id ?? candidates[0].id
        currentIDs[category.rawValue] = selectedID
        lastSelectionIDs[category.rawValue] = selectedID
        UserDefaults.standard.set(lastSelectionIDs, forKey: lastSelectionsKey)
        objectWillChange.send()
    }

    func selectCategory(_ category: DailyDuaCategory) {
        _ = currentDua(for: category)
    }

    func isSaved(_ dua: DailyDua) -> Bool { savedIDs.contains(dua.id) }

    func toggleSaved(_ dua: DailyDua) {
        if savedIDs.contains(dua.id) { savedIDs.remove(dua.id) } else { savedIDs.insert(dua.id) }
        UserDefaults.standard.set(Array(savedIDs), forKey: savedKey)
    }

    private func merge(_ incoming: [DailyDua]) {
        var result: [DailyDua] = []
        var seen = Set<String>()
        for dua in incoming + DailyDua.curated where seen.insert(dua.dedupeKey).inserted { result.append(dua) }
        duas = result
    }

    private func loadCache() -> [DailyDua]? {
        guard let data = UserDefaults.standard.data(forKey: cacheKey) else { return nil }
        return try? parseAPI(data)
    }

    private func parseAPI(_ data: Data) throws -> [DailyDua] {
        let root = try JSONDecoder().decode(UmmahRoot.self, from: data)
        return root.data.duas.compactMap { item in
            let arabic = item.arabic?.trimmed ?? ""
            let translation = item.translation?.trimmed ?? ""
            let source = item.source?.trimmed ?? ""
            let reference = item.reference?.trimmed ?? ""
            guard !arabic.isEmpty, !translation.isEmpty, !source.isEmpty, !reference.isEmpty else { return nil }
            return DailyDua(id: "ummah-\(item.id ?? UUID().uuidString)", categories: [.apiCategory(item.category)], title: item.title?.trimmed ?? "", arabic: arabic, transliteration: item.transliteration?.trimmed ?? "", translation: translation, source: source, reference: reference, sourceURL: endpoint)
        }
    }
}

private struct UmmahRoot: Decodable {
    let data: UmmahData
}

private struct UmmahData: Decodable {
    let duas: [UmmahDua]
}

private struct UmmahDua: Decodable {
    let id: String?
    let category: String?
    let title: String?
    let arabic: String?
    let transliteration: String?
    let translation: String?
    let source: String?
    let reference: String?

    enum CodingKeys: String, CodingKey {
        case id, category, title, arabic, transliteration, translation, source, reference
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        if let stringID = try? container.decode(String.self, forKey: .id) {
            id = stringID
        } else if let numericID = try? container.decode(Int.self, forKey: .id) {
            id = String(numericID)
        } else {
            id = nil
        }
        category = try? container.decode(String.self, forKey: .category)
        title = try? container.decode(String.self, forKey: .title)
        arabic = try? container.decode(String.self, forKey: .arabic)
        transliteration = try? container.decode(String.self, forKey: .transliteration)
        translation = try? container.decode(String.self, forKey: .translation)
        source = try? container.decode(String.self, forKey: .source)
        reference = try? container.decode(String.self, forKey: .reference)
    }
}

private extension DailyDua {
    static let curated: [DailyDua] = [
        DailyDua(id: "quran-2-201", categories: [.general], title: "For goodness in this life and the next", arabic: "رَبَّنَآ آتِنَا فِي الدُّنْيَا حَسَنَةً وَفِي الْآخِرَةِ حَسَنَةً وَقِنَا عَذَابَ النَّارِ", transliteration: "", translation: "Our Lord! Grant us the good of this world and the Hereafter, and protect us from the torment of the Fire.", source: "Quran", reference: "Quran 2:201", sourceURL: URL(string: "https://quran.com/2/201")),
        DailyDua(id: "quran-20-114", categories: [.knowledge], title: "For knowledge", arabic: "وَقُلْ رَبِّ زِدْنِي عِلْمًا", transliteration: "", translation: "And say, “My Lord! Increase me in knowledge.”", source: "Quran", reference: "Quran 20:114", sourceURL: URL(string: "https://quran.com/20/114")),
        DailyDua(id: "quran-17-24", categories: [.general], title: "For mercy upon parents", arabic: "رَبِّ ارْحَمْهُمَا كَمَا رَبَّيَانِي صَغِيرًا", transliteration: "", translation: "My Lord, have mercy upon them as they brought me up when I was small.", source: "Quran", reference: "Quran 17:24", sourceURL: URL(string: "https://quran.com/17/24")),
        DailyDua(id: "quran-3-8", categories: [.general], title: "For steadfast hearts", arabic: "رَبَّنَا لَا تُزِغْ قُلُوبَنَا بَعْدَ إِذْ هَدَيْتَنَا وَهَبْ لَنَا مِن لَّدُنكَ رَحْمَةً ۚ إِنَّكَ أَنتَ الْوَهَّابُ", transliteration: "", translation: "Our Lord, do not let our hearts deviate after You have guided us. Grant us Your mercy. You are indeed the Giver of all bounties.", source: "Quran", reference: "Quran 3:8", sourceURL: URL(string: "https://quran.com/3/8")),
        DailyDua(id: "bukhari-6306", categories: [.morning, .evening], title: "Sayyid al-Istighfar", arabic: "اللَّهُمَّ أَنْتَ رَبِّي، لَا إِلَهَ إِلَّا أَنْتَ، خَلَقْتَنِي وَأَنَا عَبْدُكَ، وَأَنَا عَلَىٰ عَهْدِكَ وَوَعْدِكَ مَا اسْتَطَعْتُ، أَعُوذُ بِكَ مِنْ شَرِّ مَا صَنَعْتُ، أَبُوءُ لَكَ بِنِعْمَتِكَ عَلَيَّ، وَأَبُوءُ بِذَنْبِي، فَاغْفِرْ لِي، فَإِنَّهُ لَا يَغْفِرُ الذُّنُوبَ إِلَّا أَنْتَ", transliteration: "", translation: "O Allah, You are my Lord; there is no god but You. You created me and I am Your servant, and I keep Your covenant and promise as best I can. I seek refuge in You from the evil of what I have done. I acknowledge Your blessings upon me and my sin, so forgive me; none forgives sins except You.", source: "Sahih al-Bukhari", reference: "Sahih al-Bukhari 6306", sourceURL: URL(string: "https://sunnah.com/bukhari:6306")),
        DailyDua(id: "muslim-591", categories: [.afterPrayer], title: "After prayer", arabic: "اللَّهُمَّ أَنْتَ السَّلَامُ وَمِنْكَ السَّلَامُ تَبَارَكْتَ ذَا الْجَلَالِ وَالْإِكْرَامِ", transliteration: "", translation: "O Allah, You are Peace and from You is peace. Blessed are You, Possessor of majesty and honor.", source: "Sahih Muslim", reference: "Sahih Muslim 591", sourceURL: URL(string: "https://sunnah.com/muslim:591")),
        DailyDua(id: "muslim-597a", categories: [.afterPrayer], title: "After prayer", arabic: "لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَىٰ كُلِّ شَيْءٍ قَدِيرٌ", transliteration: "", translation: "There is no god but Allah alone, with no partner. To Him belongs sovereignty and praise, and He is powerful over all things.", source: "Sahih Muslim", reference: "Sahih Muslim 597a", sourceURL: URL(string: "https://sunnah.com/muslim:597a")),
        DailyDua(id: "bukhari-6324-sleep", categories: [.sleep], title: "Before sleep", arabic: "بِاسْمِكَ اللَّهُمَّ أَمُوتُ وَأَحْيَا", transliteration: "", translation: "In Your name, O Allah, I die and I live.", source: "Sahih al-Bukhari", reference: "Sahih al-Bukhari 6324", sourceURL: URL(string: "https://sunnah.com/bukhari:6324")),
        DailyDua(id: "bukhari-6324-waking", categories: [.morning], title: "Upon waking", arabic: "الْحَمْدُ لِلَّهِ الَّذِي أَحْيَانَا بَعْدَ مَا أَمَاتَنَا وَإِلَيْهِ النُّشُورُ", transliteration: "", translation: "All praise is for Allah, who gave us life after causing us to die, and to Him is the resurrection.", source: "Sahih al-Bukhari", reference: "Sahih al-Bukhari 6324", sourceURL: URL(string: "https://sunnah.com/bukhari:6324")),
        DailyDua(id: "muslim-2723a", categories: [.evening], title: "Evening remembrance", arabic: "أَمْسَيْنَا وَأَمْسَى الْمُلْكُ لِلَّهِ، وَالْحَمْدُ لِلَّهِ، لَا إِلَهَ إِلَّا اللَّهُ وَحْدَهُ لَا شَرِيكَ لَهُ، لَهُ الْمُلْكُ وَلَهُ الْحَمْدُ وَهُوَ عَلَىٰ كُلِّ شَيْءٍ قَدِيرٌ. اللَّهُمَّ أَسْأَلُكَ خَيْرَ هَذِهِ اللَّيْلَةِ وَأَعُوذُ بِكَ مِنْ شَرِّ هَذِهِ اللَّيْلَةِ وَشَرِّ مَا بَعْدَهَا. اللَّهُمَّ إِنِّي أَعُوذُ بِكَ مِنَ الْكَسَلِ وَسُوءِ الْكِبَرِ. اللَّهُمَّ إِنِّي أَعُوذُ بِكَ مِنْ عَذَابٍ فِي النَّارِ وَعَذَابٍ فِي الْقَبْرِ", transliteration: "", translation: "We have entered the evening, and all dominion belongs to Allah. Praise is for Allah. There is no god but Allah alone, without partner; His is the dominion and praise, and He has power over all things. My Lord, I ask You for the good of this night and seek refuge in You from its evil and the evil after it. I seek refuge in You from laziness and the trials of old age, and from punishment in the Fire and the grave.", source: "Sahih Muslim", reference: "Sahih Muslim 2723a", sourceURL: URL(string: "https://sunnah.com/muslim:2723"))
    ]
}

private extension String {
    var trimmed: String { trimmingCharacters(in: .whitespacesAndNewlines) }
    var normalizedDuaText: String {
        folding(options: [.diacriticInsensitive, .caseInsensitive], locale: .current)
            .split(whereSeparator: { $0.isWhitespace || $0 == "-" || $0 == ":" })
            .joined(separator: " ")
    }
}
