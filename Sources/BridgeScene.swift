import SwiftUI

struct BridgeScene: View {
    @EnvironmentObject private var viewModel: PrayerViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @AppStorage("scene.animation") private var animationsEnabled = true

    private let zakhoTimeZone = TimeZone(identifier: "Asia/Baghdad") ?? .current

    var body: some View {
        GeometryReader { geometry in
            TimelineView(.animation(minimumInterval: 0.12, paused: reduceMotion || !animationsEnabled)) { timeline in
                let date = timeline.date
                let weather = viewModel.weather
                let condition = weather?.condition
                let isDay = weather?.isDay ?? isDaylight(at: date)
                let isGoldenHour = isGoldenHour(at: date)
                let isSunset = isSunset(at: date)
                let imageName = sceneImage(isDay: isDay, isSunset: isSunset, condition: condition)
                let showWeatherEffects = true
                let isClearEnoughForSun = condition == .clear || condition == .partlyCloudy
                let showSun = isDay && isClearEnoughForSun

                ZStack {
                    LinearGradient(
                        colors: [Color(red: 0.12, green: 0.22, blue: 0.33), Color(red: 0.52, green: 0.40, blue: 0.31), Color(red: 0.04, green: 0.08, blue: 0.12)],
                        startPoint: .top,
                        endPoint: .bottom
                    )

                    Image(imageName)
                        .resizable()
                        .scaledToFill()
                        .frame(
                            width: max(1, geometry.size.width),
                            height: max(1, geometry.size.height),
                            alignment: imageName == "BridgeDawn" ? .trailing : .center
                        )
                        .clipped()

                    if showSun {
                        MovingSun(date: date, timeZone: zakhoTimeZone, size: geometry.size, isSunset: isSunset)
                            .transition(.opacity)
                    }

                    if isDay && isGoldenHour && isClearEnoughForSun {
                        LinearGradient(
                            colors: [Color.orange.opacity(0.13), .clear, Color(red: 0.98, green: 0.48, blue: 0.30).opacity(0.07)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .blendMode(.softLight)
                    }

                    if showWeatherEffects, condition == .cloudy || condition == .partlyCloudy {
                        MovingClouds(date: date, size: geometry.size, density: condition == .cloudy ? 0.26 : 0.15)
                    }

                    if showWeatherEffects, condition == .cloudy {
                        VStack(spacing: 0) {
                            LinearGradient(
                                colors: [Color(red: 0.22, green: 0.25, blue: 0.30).opacity(0.57), Color(red: 0.25, green: 0.28, blue: 0.33).opacity(0.38), .clear],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                            .frame(height: geometry.size.height * 0.56)
                            Spacer(minLength: 0)
                        }
                        .blendMode(.multiply)
                    }

                    if showWeatherEffects, condition == .fog {
                        LinearGradient(
                            colors: [.white.opacity(0.22), .white.opacity(0.06), .white.opacity(0.19)],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                        .blur(radius: 7)
                    }

                    if showWeatherEffects, condition == .rain || condition == .thunderstorm {
                        WeatherParticles(date: date, size: geometry.size, kind: .rain)
                            .opacity(0.62)
                    } else if showWeatherEffects, condition == .snow {
                        WeatherParticles(date: date, size: geometry.size, kind: .snow)
                            .opacity(0.70)
                    }

                    if showWeatherEffects, condition == .thunderstorm {
                        LightningFlash(date: date, size: geometry.size)
                    }

                    if isDay {
                        DistantBirds(date: date, size: geometry.size)
                            .opacity(condition == .rain || condition == .thunderstorm || condition == .fog ? 0 : 0.76)
                    } else if condition != .thunderstorm && condition != .fog {
                        NightAircraft(date: date, size: geometry.size)
                            .opacity(0.84)
                    }

                    LinearGradient(
                        stops: [
                            .init(color: Color.black.opacity(0.15), location: 0.0),
                            .init(color: Color.black.opacity(0.01), location: 0.36),
                            .init(color: Color.black.opacity(0.12), location: 0.63),
                            .init(color: Color.black.opacity(0.52), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
                .clipped()
                .animation(.easeInOut(duration: 1.2), value: imageName)
                .animation(.easeInOut(duration: 1.0), value: condition)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private func sceneImage(isDay: Bool, isSunset: Bool, condition: WeatherCondition?) -> String {
        if condition == .rain || condition == .thunderstorm { return "BridgeRain" }
        if condition == .snow { return isDay ? "BridgeDay" : "BridgeNight" }

        if !isDay { return "BridgeNight" }
        return isSunset ? "BridgeDawn" : "BridgeDay"
    }

    private func isDaylight(at date: Date) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zakhoTimeZone
        let hour = calendar.component(.hour, from: date)
        return (6..<18).contains(hour)
    }

    private func isGoldenHour(at date: Date) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zakhoTimeZone
        let hour = calendar.component(.hour, from: date)
        return (5..<8).contains(hour) || (16..<19).contains(hour)
    }

    private func isSunset(at date: Date) -> Bool {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = zakhoTimeZone
        let hour = calendar.component(.hour, from: date)
        return (16..<19).contains(hour)
    }
}

private struct MovingSun: View {
    let date: Date
    let timeZone: TimeZone
    let size: CGSize
    let isSunset: Bool

    var body: some View {
        let point = sunPosition()
        ZStack {
            Circle()
                .fill(Color(red: 1.0, green: 0.70, blue: 0.28).opacity(0.34))
                .frame(width: 94, height: 94)
                .blur(radius: 21)
            Circle()
                .fill(RadialGradient(colors: [.white.opacity(0.98), Color(red: 1.0, green: 0.84, blue: 0.46), Color(red: 1.0, green: 0.58, blue: 0.22)], center: .center, startRadius: 2, endRadius: 22))
                .frame(width: 33, height: 33)
                .shadow(color: .orange.opacity(0.45), radius: 23)
        }
        .position(point)
        .blendMode(.screen)
        .accessibilityHidden(true)
    }

    private func sunPosition() -> CGPoint {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let components = calendar.dateComponents([.hour, .minute], from: date)
        let minutes = Double((components.hour ?? 12) * 60 + (components.minute ?? 0))
        let progress = min(1, max(0, (minutes - 360) / 720))
        let x = size.width * CGFloat(isSunset ? 0.95 : 0.13 + progress * 0.74)
        let arc = sin(progress * .pi)
        let y = size.height * CGFloat(isSunset ? 0.32 : 0.30 - arc * 0.13)
        return CGPoint(x: x, y: y)
    }
}

private struct MovingClouds: View {
    let date: Date
    let size: CGSize
    let density: Double

    var body: some View {
        Canvas { context, canvasSize in
            let seconds = date.timeIntervalSince1970
            let cycle = seconds.truncatingRemainder(dividingBy: 156) / 156
            for index in 0..<4 {
                let width = canvasSize.width * (index.isMultiple(of: 2) ? 0.43 : 0.34)
                let cloudHeight = width * 0.22
                let travel = canvasSize.width + width * 1.8
                let stagger = Double(index) * 0.27
                let fraction = (cycle + stagger).truncatingRemainder(dividingBy: 1)
                let x = CGFloat(fraction) * travel - width * 0.7
                let y = canvasSize.height * CGFloat(0.10 + Double(index % 3) * 0.075)
                let cloudRect = CGRect(x: x, y: y, width: width, height: cloudHeight)

                var cloud = Path()
                cloud.addEllipse(in: CGRect(x: cloudRect.minX + width * 0.06, y: cloudRect.minY + cloudHeight * 0.34, width: width * 0.53, height: cloudHeight * 0.60))
                cloud.addEllipse(in: CGRect(x: cloudRect.minX + width * 0.27, y: cloudRect.minY + cloudHeight * 0.04, width: width * 0.43, height: cloudHeight * 0.82))
                cloud.addEllipse(in: CGRect(x: cloudRect.minX + width * 0.52, y: cloudRect.minY + cloudHeight * 0.25, width: width * 0.39, height: cloudHeight * 0.62))
                context.fill(cloud, with: .color(.white.opacity(density)))
            }
        }
        .blur(radius: 5)
        .blendMode(.screen)
        .accessibilityHidden(true)
    }
}

private enum WeatherParticleKind: Equatable {
    case rain
    case snow
}

private struct WeatherParticles: View {
    let date: Date
    let size: CGSize
    let kind: WeatherParticleKind

    var body: some View {
        Canvas { context, canvasSize in
            let seconds = date.timeIntervalSince1970
            for index in 0..<86 {
                let seedX = CGFloat((index * 173 + 41) % 997) / 997
                let seedY = CGFloat((index * 83 + 19) % 991) / 991
                let x = seedX * canvasSize.width
                let speed = kind == .rain ? 210.0 + Double(index % 7) * 21.0 : 22.0 + Double(index % 5) * 8.0
                let y = CGFloat((seedY * Double(canvasSize.height) + seconds * speed).truncatingRemainder(dividingBy: Double(canvasSize.height) + 36))

                if kind == .snow {
                    let diameter: CGFloat = index.isMultiple(of: 4) ? 3.2 : 2.0
                    let flake = Path(ellipseIn: CGRect(x: x, y: y, width: diameter, height: diameter))
                    context.fill(flake, with: .color(.white.opacity(0.74)))
                } else {
                    var streak = Path()
                    streak.move(to: CGPoint(x: x, y: y))
                    streak.addLine(to: CGPoint(x: x - 5, y: y + 17))
                    context.stroke(streak, with: .color(.white.opacity(0.42)), lineWidth: 0.9)
                }
            }
        }
        .blendMode(.screen)
        .accessibilityHidden(true)
    }
}

private struct LightningFlash: View {
    let date: Date
    let size: CGSize

    private var flashStrength: Double {
        let phase = date.timeIntervalSince1970.truncatingRemainder(dividingBy: 23)
        if phase < 0.19 { return 0.76 }
        if (0.34..<0.47).contains(phase) { return 0.48 }
        return 0
    }

    var body: some View {
        Canvas { context, canvasSize in
            let phase = date.timeIntervalSince1970.truncatingRemainder(dividingBy: 23)
            guard phase < 0.19 || (0.34..<0.47).contains(phase) else { return }
            var bolt = Path()
            bolt.move(to: CGPoint(x: canvasSize.width * 0.64, y: canvasSize.height * 0.14))
            bolt.addLine(to: CGPoint(x: canvasSize.width * 0.58, y: canvasSize.height * 0.24))
            bolt.addLine(to: CGPoint(x: canvasSize.width * 0.63, y: canvasSize.height * 0.25))
            bolt.addLine(to: CGPoint(x: canvasSize.width * 0.53, y: canvasSize.height * 0.39))
            context.stroke(bolt, with: .color(.white.opacity(flashStrength)), style: StrokeStyle(lineWidth: 2.1, lineCap: .round, lineJoin: .round))
            context.stroke(bolt, with: .color(.cyan.opacity(flashStrength * 0.45)), style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
        }
        .background(Color.white.opacity(flashStrength * 0.12))
        .blendMode(.screen)
        .accessibilityHidden(true)
    }
}

private struct DistantBirds: View {
    let date: Date
    let size: CGSize

    var body: some View {
        Canvas { context, canvasSize in
            let cycle = date.timeIntervalSince1970.truncatingRemainder(dividingBy: 34) / 34
            for index in 0..<3 {
                let x = CGFloat(cycle) * (canvasSize.width + 70) - 35 + CGFloat(index) * 19
                let y = canvasSize.height * CGFloat(0.31 + Double(index) * 0.045)
                let wing: CGFloat = 3.5 + CGFloat(index % 2)
                var bird = Path()
                bird.move(to: CGPoint(x: x - wing, y: y))
                bird.addQuadCurve(to: CGPoint(x: x, y: y + 1.5), control: CGPoint(x: x - wing * 0.48, y: y - 2.4))
                bird.addQuadCurve(to: CGPoint(x: x + wing, y: y), control: CGPoint(x: x + wing * 0.48, y: y - 2.4))
                context.stroke(bird, with: .color(.white.opacity(0.76)), lineWidth: 1.15)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct NightAircraft: View {
    let date: Date
    let size: CGSize

    var body: some View {
        Canvas { context, canvasSize in
            let seconds = date.timeIntervalSince1970
            let cycle = seconds.truncatingRemainder(dividingBy: 96) / 96
            let x = CGFloat(cycle) * (canvasSize.width + 36) - 18
            let y = canvasSize.height * 0.255

            var fuselage = Path()
            fuselage.move(to: CGPoint(x: x - 7, y: y))
            fuselage.addLine(to: CGPoint(x: x + 8, y: y))
            fuselage.addLine(to: CGPoint(x: x + 10, y: y + 1))
            fuselage.addLine(to: CGPoint(x: x + 7, y: y + 2))
            fuselage.addLine(to: CGPoint(x: x - 7, y: y + 2))
            fuselage.closeSubpath()
            context.fill(fuselage, with: .color(.white.opacity(0.86)))

            var wing = Path()
            wing.move(to: CGPoint(x: x - 1, y: y - 3))
            wing.addLine(to: CGPoint(x: x + 2, y: y + 1))
            wing.addLine(to: CGPoint(x: x - 2, y: y + 2))
            wing.closeSubpath()
            context.fill(wing, with: .color(.white.opacity(0.78)))

            var tail = Path()
            tail.move(to: CGPoint(x: x - 5, y: y - 1.4))
            tail.addLine(to: CGPoint(x: x - 3, y: y + 0.6))
            tail.addLine(to: CGPoint(x: x - 6, y: y + 1.5))
            tail.closeSubpath()
            context.fill(tail, with: .color(.white.opacity(0.75)))

            let blink = sin(seconds * 2.4) > 0.2 ? 1.0 : 0.18
            let light = Path(ellipseIn: CGRect(x: x + 7, y: y - 1.1, width: 2.0, height: 2.0))
            context.fill(light, with: .color(Color.red.opacity(blink)))
            let glint = Path(ellipseIn: CGRect(x: x - 7, y: y + 0.2, width: 1.5, height: 1.5))
            context.fill(glint, with: .color(Color.white.opacity(0.78)))
        }
        .blur(radius: 0.15)
        .accessibilityHidden(true)
    }
}
