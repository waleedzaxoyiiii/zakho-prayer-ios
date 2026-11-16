import SwiftUI

struct BridgeScene: View {
    @EnvironmentObject private var viewModel: PrayerViewModel
    @AppStorage("scene.mode") private var sceneMode = "Automatic"

    var body: some View {
        GeometryReader { geometry in
            TimelineView(.periodic(from: .now, by: 300)) { timeline in
                let condition = viewModel.weather?.condition
                let isDay = viewModel.weather?.isDay
                let nextPrayer = viewModel.nextPrayerName
                let imageName = sceneImage(
                    for: timeline.date,
                    nextPrayer: nextPrayer,
                    condition: condition,
                    isDay: isDay
                )

                ZStack {
                    // Keep a colored fallback visible if an asset catalog image cannot load.
                    LinearGradient(
                        colors: [
                            Color(red: 0.24, green: 0.36, blue: 0.48),
                            Color(red: 0.64, green: 0.48, blue: 0.34),
                            Color(red: 0.08, green: 0.12, blue: 0.18)
                        ],
                        startPoint: .topLeading,
                        endPoint: .bottomTrailing
                    )

                    Image(imageName)
                        .resizable()
                        .scaledToFill()
                        .frame(width: max(1, geometry.size.width), height: max(1, geometry.size.height))
                        .clipped()

                    LinearGradient(
                        stops: [
                            .init(color: Color.black.opacity(0.34), location: 0.0),
                            .init(color: Color.black.opacity(0.02), location: 0.34),
                            .init(color: Color.black.opacity(0.18), location: 0.62),
                            .init(color: Color.black.opacity(0.66), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )

                    prayerAtmosphere(for: nextPrayer)
                    weatherOverlay(for: condition)
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
                .animation(.easeInOut(duration: 1.4), value: imageName)
                .animation(.easeInOut(duration: 1.0), value: condition)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func sceneImage(for date: Date, nextPrayer: String, condition: WeatherCondition?, isDay: Bool?) -> String {
        let prayerScene = sceneForNextPrayer(nextPrayer, date: date, isDay: isDay)

        // The next-prayer-only setting intentionally ignores current weather.
        if sceneMode == "Time of day" {
            return prayerScene
        }

        if condition == .rain || condition == .thunderstorm {
            return "BridgeRain"
        }

        return prayerScene
    }

    @ViewBuilder
    private func prayerAtmosphere(for nextPrayer: String) -> some View {
        if nextPrayer == "Fajr" && sceneMode != "Time of day" {
            LinearGradient(
                colors: [.orange.opacity(0.20), .clear, .clear],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
            .blendMode(.screen)
        } else if nextPrayer == "Maghrib" && sceneMode != "Time of day" {
            LinearGradient(
                colors: [.clear, .orange.opacity(0.16), .pink.opacity(0.20)],
                startPoint: .top,
                endPoint: .bottom
            )
            .blendMode(.screen)
        }
    }

    @ViewBuilder
    private func weatherOverlay(for condition: WeatherCondition?) -> some View {
        if sceneMode != "Time of day" {
            if condition == .rain || condition == .thunderstorm {
                WeatherTexture(isSnow: false)
                    .opacity(0.38)
            } else if condition == .snow {
                WeatherTexture(isSnow: true)
                    .opacity(0.30)
            } else if condition == .fog {
                LinearGradient(
                    colors: [.white.opacity(0.22), .white.opacity(0.04), .white.opacity(0.18)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
                .blur(radius: 5)
            } else if condition == .cloudy {
                LinearGradient(
                    colors: [
                        .gray.opacity(sceneMode == "Weather first" ? 0.31 : 0.20),
                        .black.opacity(0.08),
                        .gray.opacity(0.22)
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            } else if condition == .partlyCloudy {
                LinearGradient(
                    colors: [.white.opacity(0.08), .clear, .gray.opacity(0.10)],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            }
        }
    }

    private func sceneForNextPrayer(_ nextPrayer: String, date: Date, isDay: Bool?) -> String {
        switch nextPrayer {
        case "Fajr": return "BridgeDawn"
        case "Dhuhr", "Asr": return "BridgeDay"
        case "Maghrib": return "BridgeDawn"
        case "Isha": return "BridgeNight"
        default: break
        }

        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Baghdad") ?? .current
        let hour = calendar.component(.hour, from: date)
        let isNight = isDay.map { !$0 } ?? (hour < 5 || hour >= 20)
        let isGoldenHour = (5..<8).contains(hour) || (16..<20).contains(hour)
        if isNight { return "BridgeNight" }
        if isGoldenHour { return "BridgeDawn" }
        return "BridgeDay"
    }
}

private struct WeatherTexture: View {
    let isSnow: Bool

    var body: some View {
        Canvas { context, size in
            for index in 0..<54 {
                let x = CGFloat((index * 173 + 41) % 997) / 997 * size.width
                let y = CGFloat((index * 83 + 19) % 991) / 991 * size.height
                if isSnow {
                    let diameter: CGFloat = index.isMultiple(of: 4) ? 2.4 : 1.4
                    let flake = Path(ellipseIn: CGRect(x: x, y: y, width: diameter, height: diameter))
                    context.fill(flake, with: .color(.white.opacity(0.64)))
                } else {
                    var streak = Path()
                    streak.move(to: CGPoint(x: x, y: y))
                    streak.addLine(to: CGPoint(x: x - 5, y: y + 16))
                    context.stroke(streak, with: .color(.white.opacity(0.25)), lineWidth: 0.8)
                }
            }
        }
        .blendMode(.screen)
    }
}
