import CoreLocation
import Foundation

struct CurrentLocationCityService {
    @MainActor
    func resolve(language: String = "en") async throws -> PrayerCity {
        let location = try await CurrentLocationProvider().requestLocation()
        let placemarks = try await CLGeocoder().reverseGeocodeLocation(location)
        let placemark = placemarks.first
        let initialName = placemark?.locality
            ?? placemark?.subAdministrativeArea
            ?? placemark?.administrativeArea
            ?? placemark?.name
        guard let cityName = initialName?.trimmingCharacters(in: .whitespacesAndNewlines), !cityName.isEmpty else {
            throw CurrentLocationCityError.cityUnavailable
        }
        let country = placemark?.country ?? ""
        let matches = try? await CitySearchService().search("\(cityName), \(country)", language: language, count: 20)
        let nearest = matches?.min { lhs, rhs in
            distance(from: location.coordinate, to: lhs) < distance(from: location.coordinate, to: rhs)
        }
        guard let timeZoneIdentifier = placemark?.timeZone?.identifier ?? nearest?.timeZoneIdentifier,
              TimeZone(identifier: timeZoneIdentifier) != nil else {
            throw CurrentLocationCityError.timeZoneUnavailable
        }
        let countryCode = placemark?.isoCountryCode ?? nearest?.countryCode ?? ""
        let admin1 = placemark?.administrativeArea ?? nearest?.admin1
        let normalized = String(format: "%.3f-%.3f", location.coordinate.latitude, location.coordinate.longitude)
        let placeID = nearest?.id ?? cityName.lowercased().replacingOccurrences(of: " ", with: "-")
        return PrayerCity(
            id: "current-\(placeID)-\(normalized)",
            name: cityName,
            country: country,
            countryCode: countryCode,
            admin1: admin1,
            latitude: location.coordinate.latitude,
            longitude: location.coordinate.longitude,
            timeZoneIdentifier: timeZoneIdentifier
        )
    }

    private func distance(from coordinate: CLLocationCoordinate2D, to city: PrayerCity) -> CLLocationDistance {
        CLLocation(latitude: coordinate.latitude, longitude: coordinate.longitude)
            .distance(from: CLLocation(latitude: city.latitude, longitude: city.longitude))
    }
}

@MainActor
private final class CurrentLocationProvider: NSObject, CLLocationManagerDelegate {
    private let manager = CLLocationManager()
    private var continuation: CheckedContinuation<CLLocation, Error>?

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyHundredMeters
    }

    func requestLocation() async throws -> CLLocation {
        try await withCheckedThrowingContinuation { continuation in
            guard self.continuation == nil else {
                continuation.resume(throwing: CurrentLocationCityError.requestInProgress)
                return
            }
            self.continuation = continuation
            switch manager.authorizationStatus {
            case .notDetermined:
                manager.requestWhenInUseAuthorization()
            case .authorizedAlways, .authorizedWhenInUse:
                manager.requestLocation()
            case .denied, .restricted:
                finish(.failure(CurrentLocationCityError.permissionDenied))
            @unknown default:
                finish(.failure(CurrentLocationCityError.permissionDenied))
            }
        }
    }

    func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        guard continuation != nil else { return }
        switch manager.authorizationStatus {
        case .authorizedAlways, .authorizedWhenInUse:
            manager.requestLocation()
        case .denied, .restricted:
            finish(.failure(CurrentLocationCityError.permissionDenied))
        case .notDetermined:
            break
        @unknown default:
            finish(.failure(CurrentLocationCityError.permissionDenied))
        }
    }

    func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let location = locations.last, location.horizontalAccuracy >= 0 else {
            finish(.failure(CurrentLocationCityError.locationUnavailable))
            return
        }
        finish(.success(location))
    }

    func locationManager(_ manager: CLLocationManager, didFailWithError error: Error) {
        finish(.failure(error))
    }

    private func finish(_ result: Result<CLLocation, Error>) {
        guard let continuation else { return }
        self.continuation = nil
        continuation.resume(with: result)
    }
}

private enum CurrentLocationCityError: Error {
    case permissionDenied
    case locationUnavailable
    case cityUnavailable
    case timeZoneUnavailable
    case requestInProgress
}
