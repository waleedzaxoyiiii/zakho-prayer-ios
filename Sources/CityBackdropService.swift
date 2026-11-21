import Foundation
import Combine

struct CityBackdropPhoto: Codable, Equatable {
    let imageURL: URL
    let fileTitle: String
    let artist: String?
    let license: String?
    let licenseURL: URL?
    let pageURL: URL?

    var creditLine: String {
        let artistName = (artist ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let licenseName = (license ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let pieces = [artistName, licenseName, "Wikimedia Commons"].filter { !$0.isEmpty }
        return pieces.joined(separator: " · ")
    }
}

@MainActor
final class CityBackdropModel: ObservableObject {
    @Published private(set) var photo: CityBackdropPhoto?

    private let defaults = UserDefaults.standard
    private var loadedCityID: String?

    func load(for city: PrayerCity) async {
        guard !city.isZakho else {
            loadedCityID = city.id
            photo = nil
            return
        }
        guard loadedCityID != city.id else { return }
        loadedCityID = city.id
        photo = cachedPhoto(for: city)

        if let photo, isFresh(photo, city: city) { return }
        guard let fetched = try? await searchPhoto(for: city), loadedCityID == city.id else { return }
        photo = fetched
        if let data = try? JSONEncoder().encode(fetched) {
            defaults.set(data, forKey: cacheKey(for: city))
            defaults.set(Date(), forKey: cacheDateKey(for: city))
        }
    }

    private func cachedPhoto(for city: PrayerCity) -> CityBackdropPhoto? {
        guard let data = defaults.data(forKey: cacheKey(for: city)) else { return nil }
        return try? JSONDecoder().decode(CityBackdropPhoto.self, from: data)
    }

    private func isFresh(_ photo: CityBackdropPhoto, city: PrayerCity) -> Bool {
        guard photo.imageURL.scheme == "https",
              let savedAt = defaults.object(forKey: cacheDateKey(for: city)) as? Date else { return false }
        return Date().timeIntervalSince(savedAt) < 30 * 24 * 60 * 60
    }

    private func cacheKey(for city: PrayerCity) -> String { "city.backdrop.photo.\(city.cacheKey).v1" }
    private func cacheDateKey(for city: PrayerCity) -> String { "city.backdrop.photo.date.\(city.cacheKey).v1" }

    private func searchPhoto(for city: PrayerCity) async throws -> CityBackdropPhoto? {
        let query = "\(city.name) \(city.country) city skyline"
        var components = URLComponents()
        components.scheme = "https"
        components.host = "commons.wikimedia.org"
        components.path = "/w/api.php"
        components.queryItems = [
            URLQueryItem(name: "action", value: "query"),
            URLQueryItem(name: "format", value: "json"),
            URLQueryItem(name: "generator", value: "search"),
            URLQueryItem(name: "gsrsearch", value: query),
            URLQueryItem(name: "gsrnamespace", value: "6"),
            URLQueryItem(name: "gsrlimit", value: "8"),
            URLQueryItem(name: "prop", value: "imageinfo"),
            URLQueryItem(name: "iiprop", value: "url|extmetadata"),
            URLQueryItem(name: "iiurlwidth", value: "1600")
        ]
        guard let url = components.url else { return nil }

        var request = URLRequest(url: url)
        request.timeoutInterval = 15
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("ZakhoPrayer/1.1.14 (iOS city backdrop)", forHTTPHeaderField: "User-Agent")
        let (data, response) = try await URLSession.shared.data(for: request)
        guard let http = response as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return nil }

        let payload = try JSONDecoder().decode(CommonsSearchResponse.self, from: data)
        let candidates = (payload.query?.pages?.values ?? Dictionary<Int, CommonsPage>().values)
            .sorted { ($0.index ?? Int.max) < ($1.index ?? Int.max) }
        for page in candidates {
            guard let info = page.imageInfo?.first,
                  let imageURL = info.thumbURL ?? info.url,
                  imageURL.scheme == "https",
                  isTrustedWikimediaHost(imageURL.host) else { continue }
            let metadata = info.extMetadata ?? [:]
            let artist = Self.plainText(metadata["Artist"]?.value)
                ?? Self.plainText(metadata["Credit"]?.value)
            let license = Self.plainText(metadata["LicenseShortName"]?.value)
            let licenseURL = URL(string: Self.plainText(metadata["LicenseUrl"]?.value) ?? "")
            let pageURL = URL(string: "https://commons.wikimedia.org/wiki/\(page.title.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? page.title)")
            return CityBackdropPhoto(imageURL: imageURL, fileTitle: page.title, artist: artist,
                                     license: license, licenseURL: licenseURL, pageURL: pageURL)
        }
        return nil
    }

    private func isTrustedWikimediaHost(_ host: String?) -> Bool {
        guard let host = host?.lowercased() else { return false }
        return host == "wikimedia.org" || host.hasSuffix(".wikimedia.org")
    }

    private static func plainText(_ value: String?) -> String? {
        guard let value, !value.isEmpty else { return nil }
        let stripped = value.replacingOccurrences(of: "<[^>]+>", with: "", options: .regularExpression)
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&quot;", with: "\"")
            .replacingOccurrences(of: "&#39;", with: "'")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        return stripped.isEmpty ? nil : stripped
    }
}

private struct CommonsSearchResponse: Decodable {
    let query: CommonsQuery?
}

private struct CommonsQuery: Decodable {
    let pages: [Int: CommonsPage]?
}

private struct CommonsPage: Decodable {
    let title: String
    let index: Int?
    let imageInfo: [CommonsImageInfo]?

    enum CodingKeys: String, CodingKey {
        case title, index
        case imageInfo = "imageinfo"
    }
}

private struct CommonsImageInfo: Decodable {
    let url: URL?
    let thumbURL: URL?
    let extMetadata: [String: CommonsMetadataValue]?

    enum CodingKeys: String, CodingKey {
        case url
        case thumbURL = "thumburl"
        case extMetadata = "extmetadata"
    }
}

private struct CommonsMetadataValue: Decodable {
    let value: String?
}
