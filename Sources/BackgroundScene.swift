import Foundation

/// User-selectable local scene families. Time-of-day and weather remain live overlays;
/// only the selected family is persisted here.
enum BackgroundScene: String, CaseIterable, Identifiable, Hashable {
    case bridge
    case mountainLake
    case forest
    case coast

    static let preferenceKey = "scene.background"

    var id: String { rawValue }

    func assetName(solarElevationDegrees: Double) -> String? {
        switch self {
        case .bridge: return nil
        case .mountainLake: return solarElevationDegrees < -6 ? "SceneMountainNight" : "SceneMountain"
        case .forest: return solarElevationDegrees < -6 ? "SceneForestNight" : "SceneForest"
        case .coast: return solarElevationDegrees < -6 ? "SceneCoastNight" : "SceneCoast"
        }
    }

    func title(language: String) -> String {
        switch self {
        case .bridge: return language == "ar" ? "جسر دلال" : "Dalal Bridge"
        case .mountainLake: return language == "ar" ? "بحيرة جبلية" : "Mountain Lake"
        case .forest: return language == "ar" ? "غابة هادئة" : "Quiet Forest"
        case .coast: return language == "ar" ? "ساحل مفتوح" : "Open Coast"
        }
    }

    var subtitle: String {
        switch self {
        case .bridge: return "BridgeDawn · BridgeDay · BridgeNight · BridgeRain"
        case .mountainLake: return "SceneMountain"
        case .forest: return "SceneForest"
        case .coast: return "SceneCoast"
        }
    }

    var symbol: String {
        switch self {
        case .bridge: return "building.columns.fill"
        case .mountainLake: return "mountain.2.fill"
        case .forest: return "tree.fill"
        case .coast: return "water.waves"
        }
    }
}
