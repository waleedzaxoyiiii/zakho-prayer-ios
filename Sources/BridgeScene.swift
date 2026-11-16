import SwiftUI

struct BridgeScene: View {
    @EnvironmentObject private var viewModel: PrayerViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("scene.animation") private var animationsEnabled = true
    @StateObject private var moonModel = LiveMoonModel()

    private let zakhoTimeZone = TimeZone(identifier: "Asia/Baghdad") ?? .current

    var body: some View {
        GeometryReader { geometry in
            TimelineView(.animation(
                minimumInterval: 0.5,
                paused: reduceMotion || !animationsEnabled || scenePhase != .active
            )) { timeline in
                sceneContent(at: timeline.date, size: geometry.size)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: scenePhase) {
            guard scenePhase == .active else { return }
            await moonModel.refreshIfNeeded()
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 6 * 60 * 60 * 1_000_000_000)
                if Task.isCancelled { break }
                await moonModel.refreshIfNeeded()
            }
        }
    }

    private func sceneContent(at date: Date, size: CGSize) -> some View {
        let weather = viewModel.isWeatherStale ? nil : viewModel.weather
        let solar = SolarPositionCalculator.position(at: date)
        let effects = SkyWeatherEffects(
            condition: weather?.condition,
            cloudCoverPercent: weather?.cloudCoverPercent,
            precipitationMillimeters: weather?.precipitationMillimeters,
            humidityPercent: weather?.humidityPercent
        )
        let moon = moonModel.phase(at: date)
        let isNight = solar.elevationDegrees < -6
        let isWet = weather?.condition == .rain || weather?.condition == .thunderstorm
        let backgroundName = backgroundImageName(elevation: solar.elevationDegrees, isWet: isWet)
        let daylight = SkyMath.smoothstep(-8, 14, solar.elevationDegrees)
        let tint = Color(
            red: 0.23 + daylight * 0.77,
            green: 0.31 + daylight * 0.69,
            blue: 0.50 + daylight * 0.50
        )
        let canShowMoon = isNight
            && moon.illuminatedFraction > 0.035
            && effects.cloudCover < 0.88
            && !isWet
            && weather?.condition != .some(.fog)

        return ZStack {
            Image(backgroundName)
                .resizable()
                .scaledToFill()
                .frame(width: max(1, size.width), height: max(1, size.height), alignment: .center)
                .clipped()
                .colorMultiply(tint)

            if canShowMoon {
                MovingMoon(date: date, timeZone: zakhoTimeZone, phase: moon, size: size)
            }

            if weather?.condition == .some(.snow) {
                Snowfall(date: date)
            }

            if effects.fogOpacity > 0 {
                LinearGradient(
                    colors: [.clear, Color.white.opacity(effects.fogOpacity * 0.25), Color.white.opacity(effects.fogOpacity * 0.65)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .blendMode(.screen)
            }

            LinearGradient(
                stops: [
                    .init(color: Color.black.opacity(0.12), location: 0),
                    .init(color: .clear, location: 0.48),
                    .init(color: Color.black.opacity(0.42), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .animation(.easeInOut(duration: 1.5), value: backgroundName)
    }

    private func backgroundImageName(elevation: Double, isWet: Bool) -> String {
        if isWet { return "BridgeRain" }
        if elevation >= -7 && elevation < 9 { return "BridgeDawn" }
        return "BridgeDay"
    }
}

private struct MovingMoon: View {
    let date: Date
    let timeZone: TimeZone
    let phase: MoonPhase
    let size: CGSize

    var body: some View {
        let hour = localHour(at: date)
        let transitHour = (12 + phase.cycleProgress * 24).truncatingRemainder(dividingBy: 24)
        let rawHourAngle = hour - transitHour
        let hourAngle = rawHourAngle > 12 ? rawHourAngle - 24 : rawHourAngle < -12 ? rawHourAngle + 24 : rawHourAngle
        let x = size.width * CGFloat(SkyMath.clamp(0.5 + hourAngle / 24 * 0.82, 0.12, 0.88))
        let y = size.height * CGFloat(0.18 + abs(hourAngle) / 12 * 0.14)

        MoonPhaseDisk(phase: phase)
            .frame(width: 30, height: 30)
            .position(x: x, y: y)
            .shadow(color: Color(red: 0.67, green: 0.79, blue: 1).opacity(0.14), radius: 9)
            .accessibilityHidden(true)
    }

    private func localHour(at date: Date) -> Double {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.hour, .minute], from: date)
        return Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60
    }
}

private struct MoonPhaseDisk: View {
    let phase: MoonPhase

    private var shadowOffset: CGFloat {
        let radius: CGFloat = 15
        if phase.cycleProgress <= 0.5 {
            return -radius * 4 * CGFloat(phase.cycleProgress)
        }
        return radius * 4 * CGFloat(1 - phase.cycleProgress)
    }

    var body: some View {
        ZStack {
            Circle()
                .fill(RadialGradient(
                    colors: [Color(red: 0.96, green: 0.94, blue: 0.82), Color(red: 0.78, green: 0.83, blue: 0.91)],
                    center: .init(x: 0.38, y: 0.34),
                    startRadius: 1,
                    endRadius: 19
                ))
            Circle()
                .fill(RadialGradient(
                    colors: [Color(red: 0.10, green: 0.15, blue: 0.25), Color(red: 0.04, green: 0.08, blue: 0.16)],
                    center: .init(x: 0.34, y: 0.32),
                    startRadius: 1,
                    endRadius: 19
                ))
                .offset(x: shadowOffset)
        }
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.white.opacity(0.24), lineWidth: 0.7))
    }
}

private struct Snowfall: View {
    let date: Date

    var body: some View {
        Canvas { context, size in
            let seconds = date.timeIntervalSince1970
            for index in 0..<54 {
                let seed = UInt64(index)
                let x = CGFloat(SkyMath.deterministicValue(0x5A0, seed * 3) * Double(size.width))
                let baseY = SkyMath.deterministicValue(0x5A1, seed * 3 + 1) * Double(size.height)
                let drift = sin(seconds * 0.32 + Double(index)) * 12
                let y = (baseY + seconds * (12 + Double(index % 6) * 3)).truncatingRemainder(dividingBy: Double(size.height))
                let diameter: CGFloat = index.isMultiple(of: 5) ? 2.8 : 1.8
                let flake = Path(ellipseIn: CGRect(x: x + drift, y: CGFloat(y), width: diameter, height: diameter))
                context.fill(flake, with: .color(.white.opacity(0.58)))
            }
        }
        .accessibilityHidden(true)
    }
}
