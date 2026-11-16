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
                minimumInterval: 0.2,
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

    @ViewBuilder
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
        let isDark = solar.elevationDegrees < -6
        let canShowSun = solar.elevationDegrees > -0.833
            && (weather?.condition == nil || weather?.condition == .clear || weather?.condition == .partlyCloudy)
            && effects.cloudCover < 0.68
        let canShowMoon = isDark && moon.illuminatedFraction > 0.035 && effects.cloudCover < 0.92
        let canShowStars = solar.elevationDegrees < -5 && effects.starsVisibility > 0.03
        let windSpeed = max(0, weather?.windSpeedKmh ?? 0)
        let windDirection = weather?.windDirectionDegrees ?? 270
        let motionEnabled = animationsEnabled && !reduceMotion && scenePhase == .active
        let allowsAirTraffic = weather?.condition == nil
            || weather?.condition == .clear
            || weather?.condition == .partlyCloudy
            || weather?.condition == .cloudy

        ZStack {
            LiveSkyGradient(solar: solar, weather: weather, effects: effects)

            if canShowStars {
                StarField(date: date, visibility: effects.starsVisibility)
                    .opacity(1 - SkyMath.smoothstep(-8, 1, solar.elevationDegrees))
            }

            if motionEnabled
                && canShowStars
                && effects.cloudCover < 0.42
                && effects.rainIntensity == 0
                && effects.snowIntensity == 0
                && weather?.condition != .some(.fog) {
                ShootingStars(date: date, timeZone: zakhoTimeZone)
                    .opacity(effects.starsVisibility)
            }

            if canShowSun {
                MovingSun(position: solar, size: size)
                    .transition(.opacity)
            }

            if canShowMoon {
                MovingMoon(date: date, timeZone: zakhoTimeZone, phase: moon, size: size)
                    .transition(.opacity)
            }

            if effects.cloudCover > 0.10 {
                MovingCloudLayers(
                    date: date,
                    windSpeedKmh: windSpeed,
                    windDirectionDegrees: windDirection,
                    cloudCover: effects.cloudCover
                )
                .transition(.opacity)
            }

            if effects.fogOpacity > 0 {
                AtmosphericFog(date: date, opacity: effects.fogOpacity, windSpeedKmh: windSpeed)
                    .transition(.opacity)
            }

            Image("BridgePromenade")
                .resizable()
                .scaledToFill()
                .frame(width: max(1, size.width), height: max(1, size.height), alignment: .center)
                .clipped()
                .colorMultiply(foregroundTint(elevation: solar.elevationDegrees, effects: effects))
                .accessibilityHidden(true)

            if effects.rainIntensity > 0 {
                WeatherParticles(
                    date: date,
                    kind: .rain,
                    intensity: effects.rainIntensity,
                    windSpeedKmh: windSpeed,
                    windDirectionDegrees: windDirection
                )
                .transition(.opacity)
            } else if effects.snowIntensity > 0 {
                WeatherParticles(
                    date: date,
                    kind: .snow,
                    intensity: effects.snowIntensity,
                    windSpeedKmh: windSpeed,
                    windDirectionDegrees: windDirection
                )
                .transition(.opacity)
            }

            if solar.elevationDegrees > -0.833
                && effects.cloudCover < 0.78
                && weather?.condition != .some(.rain)
                && weather?.condition != .some(.snow)
                && weather?.condition != .some(.thunderstorm)
                && weather?.condition != .some(.fog)
                && motionEnabled {
                DistantBirdFlock(date: date, timeZone: zakhoTimeZone, isBright: solar.daylightWeight > 0.45)
                    .transition(.opacity)
            }

            if motionEnabled && allowsAirTraffic {
                DistantAircraft(date: date, timeZone: zakhoTimeZone, isNight: isDark)
                    .transition(.opacity)
            }

            if motionEnabled && effects.allowsLightning {
                LightningFlash(date: date, timeZone: zakhoTimeZone, intensity: effects.stormIntensity)
                    .transition(.opacity)
            }

            LinearGradient(
                stops: [
                    .init(color: Color.black.opacity(0.10), location: 0),
                    .init(color: .clear, location: 0.42),
                    .init(color: Color.black.opacity(0.16), location: 0.73),
                    .init(color: Color.black.opacity(0.45), location: 1)
                ],
                startPoint: .top,
                endPoint: .bottom
            )
            .allowsHitTesting(false)
        }
        .frame(width: size.width, height: size.height)
        .clipped()
        .animation(.easeInOut(duration: 2.0), value: weather?.condition)
        .animation(.easeInOut(duration: 1.8), value: effects.cloudCover)
    }

    private func foregroundTint(elevation: Double, effects: SkyWeatherEffects) -> Color {
        let daylight = SkyMath.smoothstep(-8, 16, elevation)
        let brightness = (0.42 + daylight * 0.58) * (1.0 - effects.cloudCover * 0.13)
        return Color(
            red: min(1, brightness * (0.93 + daylight * 0.07)),
            green: min(1, brightness * (0.96 + daylight * 0.04)),
            blue: min(1, brightness * (1.05 - daylight * 0.05))
        )
    }
}

private struct LiveSkyGradient: View {
    let solar: SolarPosition
    let weather: WeatherSnapshot?
    let effects: SkyWeatherEffects

    var body: some View {
        let day = SkyMath.smoothstep(-9, 15, solar.elevationDegrees)
        let twilight = 1 - SkyMath.smoothstep(2, 24, abs(solar.elevationDegrees + 1))
        let storm = effects.stormIntensity
        let cloudy = effects.cloudCover

        let top = mix(
            mix(SkyRGB(0.018, 0.035, 0.085), SkyRGB(0.16, 0.43, 0.70), day),
            SkyRGB(0.26, 0.19, 0.32),
            twilight * 0.40
        ).mixed(with: SkyRGB(0.105, 0.125, 0.16), amount: cloudy * 0.54 + storm * 0.30)
        let middle = mix(
            mix(SkyRGB(0.08, 0.13, 0.24), SkyRGB(0.40, 0.70, 0.88), day),
            SkyRGB(0.95, 0.43, 0.26),
            twilight * 0.50
        ).mixed(with: SkyRGB(0.20, 0.23, 0.27), amount: cloudy * 0.46 + storm * 0.35)
        let horizon = mix(
            mix(SkyRGB(0.20, 0.24, 0.34), SkyRGB(0.76, 0.81, 0.80), day),
            SkyRGB(1.0, 0.56, 0.34),
            twilight * 0.58
        ).mixed(with: SkyRGB(0.30, 0.31, 0.32), amount: cloudy * 0.38 + storm * 0.30)

        LinearGradient(
            stops: [
                .init(color: top.color, location: 0),
                .init(color: middle.color, location: 0.48),
                .init(color: horizon.color, location: 1)
            ],
            startPoint: .top,
            endPoint: .bottom
        )
        .overlay {
            if let condition = weather?.condition, condition == .rain || condition == .thunderstorm {
                LinearGradient(colors: [.black.opacity(0.15), .clear], startPoint: .top, endPoint: .bottom)
            }
        }
    }

    private func mix(_ a: SkyRGB, _ b: SkyRGB, _ amount: Double) -> SkyRGB {
        a.mixed(with: b, amount: amount)
    }
}

private struct SkyRGB {
    let red: Double
    let green: Double
    let blue: Double

    init(_ red: Double, _ green: Double, _ blue: Double) {
        self.red = red
        self.green = green
        self.blue = blue
    }

    func mixed(with other: SkyRGB, amount: Double) -> SkyRGB {
        let t = SkyMath.clamp(amount, 0, 1)
        return SkyRGB(
            red + (other.red - red) * t,
            green + (other.green - green) * t,
            blue + (other.blue - blue) * t
        )
    }

    var color: Color { Color(red: red, green: green, blue: blue) }
}

private struct MovingSun: View {
    let position: SolarPosition
    let size: CGSize

    var body: some View {
        let azimuthProgress = SkyMath.clamp((position.azimuthDegrees - 88) / 184, 0.04, 0.96)
        let elevationProgress = SkyMath.clamp((position.elevationDegrees + 1) / 90, 0, 1)
        let point = CGPoint(
            x: size.width * CGFloat(azimuthProgress),
            y: size.height * CGFloat(0.54 - elevationProgress * 0.39)
        )
        let warmth = 1 - SkyMath.smoothstep(3, 33, position.elevationDegrees)

        ZStack {
            Circle()
                .fill(Color(red: 1.0, green: 0.58, blue: 0.25).opacity(0.22))
                .frame(width: 92, height: 92)
                .blur(radius: 22)
            Circle()
                .fill(RadialGradient(
                    colors: [Color.white.opacity(0.98), Color(red: 1.0, green: 0.84, blue: 0.48), Color(red: 1.0, green: 0.56 + warmth * 0.10, blue: 0.22)],
                    center: .center,
                    startRadius: 1,
                    endRadius: 22
                ))
                .frame(width: 31, height: 31)
                .shadow(color: .orange.opacity(0.38), radius: 20)
        }
        .position(point)
        .blendMode(.screen)
        .accessibilityHidden(true)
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
            .frame(width: 39, height: 39)
            .position(x: x, y: y)
            .shadow(color: Color(red: 0.67, green: 0.79, blue: 1).opacity(0.22), radius: 14)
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
        let radius: CGFloat = 19.5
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
                    endRadius: 24
                ))
            Circle()
                .fill(RadialGradient(
                    colors: [Color(red: 0.10, green: 0.15, blue: 0.25), Color(red: 0.04, green: 0.08, blue: 0.16)],
                    center: .init(x: 0.34, y: 0.32),
                    startRadius: 1,
                    endRadius: 24
                ))
                .offset(x: shadowOffset)
        }
        .clipShape(Circle())
        .overlay(Circle().stroke(Color.white.opacity(0.24), lineWidth: 0.7))
    }
}

private struct StarField: View {
    let date: Date
    let visibility: Double

    var body: some View {
        Canvas { context, size in
            let seconds = date.timeIntervalSince1970
            for index in 0..<115 {
                let id = UInt64(index)
                let x = CGFloat(SkyMath.deterministicValue(0xA11CE, id * 3) * Double(size.width))
                let y = CGFloat(SkyMath.deterministicValue(0xB007, id * 3 + 1) * Double(size.height * 0.72))
                let radius = CGFloat(0.55 + SkyMath.deterministicValue(0xC0FFEE, id) * 1.15)
                let twinkle = 0.62 + 0.38 * sin(seconds * (0.55 + Double(index % 5) * 0.10) + Double(index) * 1.7)
                let opacity = visibility * SkyMath.clamp(twinkle, 0.18, 1) * (0.34 + SkyMath.deterministicValue(0xD00D, id) * 0.55)
                let star = Path(ellipseIn: CGRect(x: x, y: y, width: radius * 2, height: radius * 2))
                context.fill(star, with: .color(.white.opacity(opacity)))
            }
        }
        .accessibilityHidden(true)
    }
}

private struct ShootingStars: View {
    let date: Date
    let timeZone: TimeZone

    var body: some View {
        Canvas { context, size in
            guard let event = SkyEventSchedule.activeEvent(
                at: date,
                timeZone: timeZone,
                channel: 0x51A7,
                gapRange: 2_400...7_800,
                durationRange: 0.9...1.4,
                longQuietProbability: 0.30,
                longQuietRange: 1_500...4_800
            ) else { return }

            let startX = size.width * CGFloat(0.10 + event.random(1) * 0.76)
            let startY = size.height * CGFloat(0.06 + event.random(2) * 0.28)
            let travel = CGFloat(42 + event.random(3) * 46) * CGFloat(event.progress)
            var trail = Path()
            trail.move(to: CGPoint(x: startX - travel, y: startY - travel * 0.30))
            trail.addLine(to: CGPoint(x: startX, y: startY))
            context.stroke(trail, with: .color(.white.opacity(0.82 * (1 - event.progress * 0.35))), style: StrokeStyle(lineWidth: 1.1, lineCap: .round))
        }
        .accessibilityHidden(true)
    }
}

private struct MovingCloudLayers: View {
    let date: Date
    let windSpeedKmh: Double
    let windDirectionDegrees: Double
    let cloudCover: Double

    var body: some View {
        Canvas { context, canvasSize in
            let seconds = date.timeIntervalSince1970
            let layers: [(width: CGFloat, heightScale: CGFloat, speed: Double, baseY: CGFloat, opacity: Double)] = [
                (0.43, 0.19, 0.72, 0.16, 0.48),
                (0.35, 0.16, 1.00, 0.27, 0.38),
                (0.52, 0.20, 1.26, 0.10, 0.28)
            ]
            for (layerIndex, layer) in layers.enumerated() {
                let width = canvasSize.width * layer.width
                let height = width * layer.heightScale
                let period = Double(canvasSize.width + width * 2)
                let bearing = (windDirectionDegrees + 180 + Double(layerIndex - 1) * 9) * Double.pi / 180
                let speed = (2.8 + min(windSpeedKmh, 55) * 0.42) * layer.speed
                let rawX = seconds * speed * sin(bearing) + Double(layerIndex) * 311
                var wrappedX = rawX.truncatingRemainder(dividingBy: period)
                if wrappedX < 0 { wrappedX += period }
                let x = CGFloat(wrappedX) - width
                let verticalDrift = seconds * speed * cos(bearing) * 0.045
                let yOffset = CGFloat(verticalDrift.truncatingRemainder(dividingBy: 34))
                let y = canvasSize.height * layer.baseY + yOffset
                let cloudAlpha = min(0.38, cloudCover * layer.opacity)
                let cloudColor = Color(red: 0.87, green: 0.91, blue: 0.96).opacity(cloudAlpha)

                for puffIndex in 0..<4 {
                    let puffX = x + width * CGFloat(puffIndex) * 0.21
                    let puffWidth = width * (puffIndex.isMultiple(of: 2) ? 0.40 : 0.34)
                    let puffHeight = height * (puffIndex.isMultiple(of: 2) ? 0.78 : 0.62)
                    let puffRect = CGRect(x: puffX, y: y + height * 0.15, width: puffWidth, height: puffHeight)
                    context.fill(Path(ellipseIn: puffRect), with: .color(cloudColor))
                }
            }
        }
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
    let kind: WeatherParticleKind
    let intensity: Double
    let windSpeedKmh: Double
    let windDirectionDegrees: Double

    var body: some View {
        Canvas { context, canvasSize in
            let count = min(104, max(10, Int(10 + intensity * 94)))
            let seconds = date.timeIntervalSince1970
            let windBearing = (windDirectionDegrees + 180) * Double.pi / 180
            let horizontalSpeed = (windSpeedKmh / 3.6) * 5.0 * sin(windBearing)
            for index in 0..<count {
                let id = Double(index)
                let seedX = SkyMath.deterministicValue(0xA93, UInt64(index) * 3 + 1)
                let seedY = SkyMath.deterministicValue(0xB71, UInt64(index) * 3 + 2)
                let drift = seconds * horizontalSpeed + id * 17
                let xRaw = seedX * Double(canvasSize.width) + drift
                let width = Double(canvasSize.width)
                var xWrapped = xRaw.truncatingRemainder(dividingBy: width)
                if xWrapped < 0 { xWrapped += width }
                let speed: Double
                if kind == .rain {
                    speed = 235 + Double(index % 8) * 31 + intensity * 95
                } else {
                    speed = 17 + Double(index % 7) * 8
                }
                var yRaw = seedY * Double(canvasSize.height) + seconds * speed
                let height = Double(canvasSize.height) + 28
                yRaw = yRaw.truncatingRemainder(dividingBy: height)
                let x = CGFloat(xWrapped)
                let y = CGFloat(yRaw)

                if kind == .snow {
                    let diameter: CGFloat = index.isMultiple(of: 5) ? 3.4 : (index.isMultiple(of: 2) ? 2.5 : 1.7)
                    let flake = Path(ellipseIn: CGRect(x: x, y: y, width: diameter, height: diameter))
                    context.fill(flake, with: .color(.white.opacity(0.52 + intensity * 0.34)))
                } else {
                    let slant = CGFloat(3 + windSpeedKmh * 0.06)
                    var streak = Path()
                    streak.move(to: CGPoint(x: x, y: y))
                    streak.addLine(to: CGPoint(x: x - slant, y: y + 18 + CGFloat(intensity * 15)))
                    context.stroke(streak, with: .color(.white.opacity(0.30 + intensity * 0.30)), lineWidth: CGFloat(0.8 + intensity * 0.45))
                }
            }
        }
        .blendMode(.screen)
        .accessibilityHidden(true)
    }
}

private struct AtmosphericFog: View {
    let date: Date
    let opacity: Double
    let windSpeedKmh: Double

    var body: some View {
        GeometryReader { geometry in
            let drift = CGFloat(sin(date.timeIntervalSince1970 * 0.025) * min(24, windSpeedKmh * 0.45))
            ZStack {
                LinearGradient(
                    colors: [.clear, Color.white.opacity(opacity * 0.35), Color.white.opacity(opacity * 0.74)],
                    startPoint: .top,
                    endPoint: .bottom
                )
                LinearGradient(
                    colors: [.clear, Color.white.opacity(opacity * 0.40), .clear],
                    startPoint: .leading,
                    endPoint: .trailing
                )
                .offset(x: drift)
                .mask(LinearGradient(colors: [.clear, .white.opacity(0.9), .clear], startPoint: .top, endPoint: .bottom))
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .blendMode(.screen)
        .accessibilityHidden(true)
    }
}

private struct LightningFlash: View {
    let date: Date
    let timeZone: TimeZone
    let intensity: Double

    var body: some View {
        let event = SkyEventSchedule.activeEvent(
            at: date,
            timeZone: timeZone,
            channel: 0x11A7,
            gapRange: 24...145,
            durationRange: 0.8...1.3,
            longQuietProbability: 0.17,
            longQuietRange: 35...210
        )
        let strength: Double = {
            guard let event else { return 0 }
            if event.progress < 0.20 { return intensity * 0.62 }
            if (0.38...0.56).contains(event.progress) { return intensity * 0.42 }
            return 0
        }()

        ZStack {
            Color.white.opacity(strength * 0.13)
            Canvas { context, size in
                guard let event else { return }
                let x = size.width * CGFloat(0.40 + event.random(2) * 0.42)
                let y = size.height * CGFloat(0.10 + event.random(3) * 0.10)
                var bolt = Path()
                bolt.move(to: CGPoint(x: x, y: y))
                bolt.addLine(to: CGPoint(x: x - size.width * 0.035, y: y + size.height * 0.09))
                bolt.addLine(to: CGPoint(x: x + size.width * 0.006, y: y + size.height * 0.105))
                bolt.addLine(to: CGPoint(x: x - size.width * 0.055, y: y + size.height * 0.23))
                context.stroke(bolt, with: .color(.white.opacity(strength)), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                context.stroke(bolt, with: .color(.cyan.opacity(strength * 0.30)), style: StrokeStyle(lineWidth: 8, lineCap: .round, lineJoin: .round))
            }
        }
        .blendMode(.screen)
        .accessibilityHidden(true)
    }
}

private struct DistantBirdFlock: View {
    let date: Date
    let timeZone: TimeZone
    let isBright: Bool

    var body: some View {
        Canvas { context, size in
            guard let event = SkyEventSchedule.activeEvent(
                at: date,
                timeZone: timeZone,
                channel: 0xB17D,
                gapRange: 105...330,
                durationRange: 13...25,
                longQuietProbability: 0.22,
                longQuietRange: 120...540
            ) else { return }

            let direction: CGFloat = event.random(1) < 0.5 ? 1 : -1
            let travel = size.width + 70
            let centerX = direction > 0
                ? -35 + CGFloat(event.progress) * travel
                : size.width + 35 - CGFloat(event.progress) * travel
            let altitude = CGFloat(0.18 + event.random(2) * 0.18)
            let flockLift = CGFloat(sin(event.progress * .pi) * 0.025)
            let baseY = size.height * (altitude - flockLift)
            let count = 2 + Int(event.random(3) * 4)
            let color = isBright ? Color(red: 0.10, green: 0.15, blue: 0.20).opacity(0.48) : Color.white.opacity(0.74)
            let seconds = date.timeIntervalSince1970

            for index in 0..<count {
                let offset = CGFloat(index) * CGFloat(6 + event.random(UInt64(index + 4)) * 8)
                let x = centerX - direction * offset
                let y = baseY + CGFloat((Double(index) - Double(count - 1) / 2) * 5)
                let wing = CGFloat(3.1 + event.random(UInt64(index + 9)) * 1.6)
                let flap = CGFloat(sin(seconds * (4.4 + Double(index) * 0.15) + Double(index) * 1.7) * 1.6)
                var bird = Path()
                bird.move(to: CGPoint(x: x - wing, y: y + flap))
                bird.addQuadCurve(to: CGPoint(x: x, y: y + 1), control: CGPoint(x: x - wing * 0.50, y: y - 2.2))
                bird.addQuadCurve(to: CGPoint(x: x + wing, y: y - flap), control: CGPoint(x: x + wing * 0.50, y: y - 2.2))
                context.stroke(bird, with: .color(color), lineWidth: 0.85)
            }
        }
        .accessibilityHidden(true)
    }
}

private struct DistantAircraft: View {
    let date: Date
    let timeZone: TimeZone
    let isNight: Bool

    var body: some View {
        Canvas { context, size in
            guard let event = SkyEventSchedule.activeEvent(
                at: date,
                timeZone: timeZone,
                channel: 0xA1F7,
                gapRange: 75...390,
                durationRange: 30...58,
                longQuietProbability: 0.20,
                longQuietRange: 150...660
            ) else { return }

            let direction: CGFloat = event.random(1) < 0.5 ? 1 : -1
            let travel = size.width + 48
            let x = direction > 0
                ? -24 + CGFloat(event.progress) * travel
                : size.width + 24 - CGFloat(event.progress) * travel
            let startY = size.height * CGFloat(0.12 + event.random(2) * 0.20)
            let curve = CGFloat(event.random(3) - 0.5) * size.height * 0.045
            let y = startY + sin(event.progress * .pi) * curve
            let scale = CGFloat(0.62 + event.random(4) * 0.62)
            let length = 12 * scale
            let lineColor = isNight ? Color.white.opacity(0.80) : Color(red: 0.14, green: 0.18, blue: 0.22).opacity(0.46)
            let blink = sin(date.timeIntervalSince1970 * 2.1 + event.random(5) * 6) > 0.15 ? 0.92 : 0.18

            var fuselage = Path()
            fuselage.move(to: CGPoint(x: x - direction * length * 0.58, y: y))
            fuselage.addLine(to: CGPoint(x: x + direction * length * 0.58, y: y))
            context.stroke(fuselage, with: .color(lineColor), style: StrokeStyle(lineWidth: 1.15 * scale, lineCap: .round))

            var wings = Path()
            wings.move(to: CGPoint(x: x - direction * length * 0.10, y: y - 3.6 * scale))
            wings.addLine(to: CGPoint(x: x + direction * length * 0.14, y: y + 2.7 * scale))
            context.stroke(wings, with: .color(lineColor.opacity(0.88)), style: StrokeStyle(lineWidth: 1.0 * scale, lineCap: .round))

            var tail = Path()
            tail.move(to: CGPoint(x: x - direction * length * 0.38, y: y - 1.8 * scale))
            tail.addLine(to: CGPoint(x: x - direction * length * 0.28, y: y + 1.6 * scale))
            context.stroke(tail, with: .color(lineColor.opacity(0.82)), style: StrokeStyle(lineWidth: 0.9 * scale, lineCap: .round))

            if isNight {
                let red = Path(ellipseIn: CGRect(x: x - direction * length * 0.04, y: y - 3.8 * scale, width: 1.7 * scale, height: 1.7 * scale))
                let green = Path(ellipseIn: CGRect(x: x + direction * length * 0.10, y: y + 2.2 * scale, width: 1.5 * scale, height: 1.5 * scale))
                context.fill(red, with: .color(Color.red.opacity(blink)))
                context.fill(green, with: .color(Color.green.opacity(blink * 0.82)))
            }
        }
        .blur(radius: 0.12)
        .accessibilityHidden(true)
    }
}

private struct ScheduledSkyEvent {
    let progress: Double
    let slot: UInt64
    let seed: UInt64

    func random(_ salt: UInt64) -> Double {
        SkyMath.deterministicValue(seed, slot * 19 + salt)
    }
}

private enum SkyEventSchedule {
    static func activeEvent(
        at date: Date,
        timeZone: TimeZone,
        channel: UInt64,
        gapRange: ClosedRange<Double>,
        durationRange: ClosedRange<Double>,
        longQuietProbability: Double,
        longQuietRange: ClosedRange<Double>
    ) -> ScheduledSkyEvent? {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day, .hour, .minute, .second], from: date)
        let dayNumber = UInt64((parts.year ?? 2026) * 10_000 + (parts.month ?? 1) * 100 + (parts.day ?? 1))
        let seed = dayNumber &+ channel &* 0x9E37_79B9_7F4A_7C15
        let secondsToday = Double((parts.hour ?? 0) * 3600 + (parts.minute ?? 0) * 60 + (parts.second ?? 0))
        let eventLimit = min(4_000, max(1, Int(secondsToday / max(1, gapRange.lowerBound)) + 3))
        var cursor = 0.0

        for index in 0..<eventLimit {
            let slot = UInt64(index)
            let gapRoll = SkyMath.deterministicValue(seed, slot * 7 + 1)
            let quietRoll = SkyMath.deterministicValue(seed, slot * 7 + 2)
            let quietLengthRoll = SkyMath.deterministicValue(seed, slot * 7 + 3)
            let durationRoll = SkyMath.deterministicValue(seed, slot * 7 + 4)
            let gap = gapRange.lowerBound + gapRoll * (gapRange.upperBound - gapRange.lowerBound)
            let extraQuiet = quietRoll < longQuietProbability
                ? longQuietRange.lowerBound + quietLengthRoll * (longQuietRange.upperBound - longQuietRange.lowerBound)
                : 0
            let start = cursor + gap + extraQuiet
            let duration = durationRange.lowerBound + durationRoll * (durationRange.upperBound - durationRange.lowerBound)
            if start > secondsToday { return nil }
            if secondsToday < start + duration {
                return ScheduledSkyEvent(progress: (secondsToday - start) / duration, slot: slot, seed: seed)
            }
            cursor = start + duration
            if cursor > 86_400 { return nil }
        }

        return nil
    }
}
