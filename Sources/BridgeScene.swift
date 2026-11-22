import SwiftUI
import UIKit

struct BridgeScene: View {
    @EnvironmentObject private var viewModel: PrayerViewModel
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.scenePhase) private var scenePhase
    @AppStorage("scene.animation") private var animationsEnabled = true
    @AppStorage(BackgroundScene.preferenceKey) private var selectedSceneRaw = BackgroundScene.bridge.rawValue
    @StateObject private var moonModel = LiveMoonModel()

    private var cityTimeZone: TimeZone { viewModel.city.timeZone }
    private let isVisible: Bool
    private let sceneOverride: BackgroundScene?

    #if targetEnvironment(simulator)
    private var isTestPreview: Bool {
        ProcessInfo.processInfo.arguments.contains("-sky-preview-immersive")
    }
    #else
    private var isTestPreview: Bool { false }
    #endif

    init(isVisible: Bool = true, sceneOverride: BackgroundScene? = nil) {
        self.isVisible = isVisible
        self.sceneOverride = sceneOverride
    }

    #if targetEnvironment(simulator)
    private let preview = SkyPreviewConfiguration(arguments: ProcessInfo.processInfo.arguments)
    #endif

    var body: some View {
        GeometryReader { geometry in
            TimelineView(.animation(
                minimumInterval: 1.0 / 24.0,
                paused: reduceMotion || (!animationsEnabled && !isTestPreview) || scenePhase != .active || !isVisible
            )) { timeline in
                sceneContent(at: timeline.date, size: geometry.size)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
        .task(id: scenePhase == .active && isVisible) {
            guard scenePhase == .active && isVisible else { return }
            await moonModel.refreshIfNeeded(timeZoneIdentifier: viewModel.city.timeZoneIdentifier)
            while !Task.isCancelled {
                try? await Task.sleep(nanoseconds: 6 * 60 * 60 * 1_000_000_000)
                if Task.isCancelled { break }
                await moonModel.refreshIfNeeded(timeZoneIdentifier: viewModel.city.timeZoneIdentifier)
            }
        }
    }

    private func sceneContent(at date: Date, size: CGSize) -> some View {
        let selectedScene = sceneOverride ?? BackgroundScene(rawValue: selectedSceneRaw) ?? .bridge
        #if targetEnvironment(simulator)
        let weather = preview.condition != nil ? nil : (viewModel.isWeatherStale ? nil : viewModel.weather)
        #else
        let weather = viewModel.isWeatherStale ? nil : viewModel.weather
        #endif
        #if targetEnvironment(simulator)
        let previewDate = preview.date ?? date
        let previewCondition = preview.condition
        let previewCloudCover = preview.cloudCoverPercent
        let forcePreviewLightning = previewCondition == .thunderstorm
        #else
        let previewDate = date
        let previewCondition: WeatherCondition? = nil
        let previewCloudCover: Int? = nil
        let forcePreviewLightning = false
        #endif
        let effectiveCondition = previewCondition ?? weather?.condition
        let solar = SolarPositionCalculator.position(
            at: previewDate,
            latitude: viewModel.city.latitude,
            longitude: viewModel.city.longitude,
            timeZone: viewModel.city.timeZone
        )
        let backgroundAsset = SkyBackgroundAsset.name(
            condition: effectiveCondition,
            solarElevationDegrees: solar.elevationDegrees,
            scene: selectedScene
        )
        let effects = SkyWeatherEffects(
            condition: effectiveCondition,
            cloudCoverPercent: previewCloudCover ?? weather?.cloudCoverPercent,
            precipitationMillimeters: (previewCondition == .rain || previewCondition == .thunderstorm) ? 5 : weather?.precipitationMillimeters,
            humidityPercent: previewCondition == .fog ? 90 : weather?.humidityPercent
        )
        let moon = moonModel.phase(at: previewDate)
        let isDark = solar.elevationDegrees < -6
        let supportsClearSky = effectiveCondition == nil
            || effectiveCondition == .clear
            || effectiveCondition == .partlyCloudy
        let supportsClearNight = effectiveCondition == nil || effectiveCondition == .clear
        let canShowSun = solar.elevationDegrees > -0.833
            && supportsClearSky
            && effects.cloudCover < 0.68
        let canShowMoon = isDark && supportsClearSky && effects.cloudCover < 0.58
        let canShowStars = isDark && supportsClearSky
            && effects.cloudCover < 0.68 && effects.starsVisibility > 0.03
        let windSpeed = max(0, weather?.windSpeedKmh ?? 0)
        let windDirection = weather?.windDirectionDegrees ?? 270
        let motionEnabled = isVisible && (animationsEnabled || isTestPreview) && !reduceMotion && scenePhase == .active
        // Cloudy nights should remain legible: the previous near-opaque multiply
        // layer could make an otherwise valid scenic photograph look black.
        let nightCloudShade = effects.cloudCover * (isDark ? 0.36 : 0.14)
        let allowsAirTraffic = effectiveCondition == nil
            || effectiveCondition == .clear
            || effectiveCondition == .partlyCloudy
            || effectiveCondition == .cloudy

        return ZStack {
            cityBackground(asset: backgroundAsset, scene: selectedScene, size: size, tint: foregroundTint(elevation: solar.elevationDegrees, effects: effects))
                .id(backgroundAsset + viewModel.city.id + selectedScene.rawValue)
                .transition(.opacity)

            LiveSkyGradient(solar: solar, condition: effectiveCondition, effects: effects)
                .opacity(0.14)
                .blendMode(.softLight)
                .frame(width: size.width, height: size.height)
                .mask(alignment: .top) {
                    Rectangle().frame(width: size.width, height: size.height * 0.53)
                }

            if nightCloudShade > 0.04 {
                LinearGradient(
                    stops: [
                        .init(color: Color(red: 0.025, green: 0.045, blue: 0.09).opacity(nightCloudShade), location: 0),
                        .init(color: Color(red: 0.10, green: 0.12, blue: 0.15).opacity(nightCloudShade * 0.7), location: 0.52),
                        .init(color: .clear, location: 1)
                    ],
                    startPoint: .top,
                    endPoint: .bottom
                )
                .frame(width: size.width, height: size.height * 0.53)
                .frame(width: size.width, height: size.height, alignment: .top)
                .blendMode(.multiply)
                .allowsHitTesting(false)
            }

            ZStack {
                if canShowStars {
                    StarField(date: previewDate, visibility: effects.starsVisibility)
                        .opacity(1 - SkyMath.smoothstep(-8, 1, solar.elevationDegrees))
                }

                if motionEnabled && canShowStars && supportsClearNight
                    && effects.cloudCover < 0.22 && effects.fogOpacity == 0 {
                    ShootingStars(date: previewDate, timeZone: cityTimeZone)
                        .opacity(effects.starsVisibility)
                }

                if canShowSun {
                    MovingSun(position: solar, size: size)
                        .transition(.opacity)
                }

                if canShowMoon {
                    PhotoAlignedMoon(phase: moon, size: size)
                        .transition(.opacity)
                }

                if effects.cloudCover > 0.10 {
                    MovingCloudLayers(
                        date: previewDate,
                        windSpeedKmh: windSpeed,
                        windDirectionDegrees: windDirection,
                        cloudCover: effects.cloudCover,
                        solarElevationDegrees: solar.elevationDegrees
                    )
                    .transition(.opacity)
                }

                if motionEnabled
                    && solar.elevationDegrees > -0.833
                    && effects.cloudCover < 0.78
                    && effectiveCondition != .some(.rain)
                    && effectiveCondition != .some(.snow)
                    && effectiveCondition != .some(.thunderstorm)
                    && effectiveCondition != .some(.fog) {
                    DistantBirdFlock(date: previewDate, timeZone: cityTimeZone, isBright: solar.daylightWeight > 0.45)
                        .transition(.opacity)
                }

                if motionEnabled && allowsAirTraffic {
                    // Navigation lights become visible through civil twilight, not only after
                    // astronomical darkness. The aircraft remains an overlay on the live sky.
                    DistantAircraft(date: previewDate, timeZone: cityTimeZone, showsNavigationLights: solar.elevationDegrees < 4)
                        .transition(.opacity)
                }
            }
            .frame(width: size.width, height: size.height)
            .mask(alignment: .top) {
                Rectangle().frame(width: size.width, height: size.height * 0.53)
            }

            if effects.fogOpacity > 0 {
                AtmosphericFog(date: previewDate, opacity: effects.fogOpacity, windSpeedKmh: windSpeed)
                    .transition(.opacity)
            }

            if effects.rainIntensity > 0 {
                WeatherParticles(
                    date: previewDate,
                    kind: .rain,
                    intensity: effects.rainIntensity,
                    windSpeedKmh: windSpeed,
                    windDirectionDegrees: windDirection
                )
                .transition(.opacity)
            } else if effects.snowIntensity > 0 {
                WeatherParticles(
                    date: previewDate,
                    kind: .snow,
                    intensity: effects.snowIntensity,
                    windSpeedKmh: windSpeed,
                    windDirectionDegrees: windDirection
                )
                .transition(.opacity)
            }

            if motionEnabled && effects.allowsLightning {
                LightningFlash(date: previewDate, timeZone: cityTimeZone, intensity: effects.stormIntensity, forcePreview: forcePreviewLightning)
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
        .animation(.easeInOut(duration: 2.2), value: backgroundAsset)
    }

    private func foregroundTint(elevation: Double, effects: SkyWeatherEffects) -> Color {
        let daylight = SkyMath.smoothstep(-8, 16, elevation)
        let nightBrightness = effects.rainIntensity > 0 ? 0.60 : 0.82
        let brightness = (nightBrightness + daylight * (1.0 - nightBrightness)) * (1.0 - effects.cloudCover * 0.10)
        return Color(
            red: min(1, brightness * (0.93 + daylight * 0.07)),
            green: min(1, brightness * (0.96 + daylight * 0.04)),
            blue: min(1, brightness * (1.05 - daylight * 0.05))
        )
    }

    @ViewBuilder
    private func cityBackground(asset: String, scene: BackgroundScene, size: CGSize, tint: Color) -> some View {
        if scene == .bridge, !viewModel.city.isZakho, let photo = viewModel.cityBackdropPhoto {
            AsyncImage(url: photo.imageURL) { phase in
                Group {
                    if let image = phase.image {
                        image.resizable().scaledToFill()
                    } else {
                        localBackgroundImage(asset: asset)
                    }
                }
                .frame(width: max(1, size.width), height: max(1, size.height), alignment: .center)
                .clipped()
            }
            .overlay {
                LinearGradient(colors: [.black.opacity(0.18), .clear, .black.opacity(0.20)], startPoint: .top, endPoint: .bottom)
            }
            .colorMultiply(tint)
            .accessibilityHidden(true)
        } else {
            localBackgroundImage(asset: asset)
                .frame(width: max(1, size.width), height: max(1, size.height), alignment: .center)
                .clipped()
                .colorMultiply(tint)
                .accessibilityHidden(true)
        }
    }

    /// Asset-catalog lookup is explicit so a missing resource can never render as a black view.
    @ViewBuilder
    private func localBackgroundImage(asset: String) -> some View {
        let bundledJPEG = Bundle.main.path(forResource: asset, ofType: "jpg")
            .flatMap { UIImage(contentsOfFile: $0) }
        if let image = bundledJPEG
            ?? UIImage(named: asset)
            ?? UIImage(named: SkyBackgroundAsset.day.rawValue) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
        } else {
            LinearGradient(
                colors: [Color(red: 0.12, green: 0.28, blue: 0.48), Color(red: 0.72, green: 0.78, blue: 0.70)],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }
}

private struct LiveSkyGradient: View {
    let solar: SolarPosition
    let condition: WeatherCondition?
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
            if condition == .rain || condition == .thunderstorm {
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
            y: size.height * CGFloat(0.45 - elevationProgress * 0.31)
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

// BridgeNight already contains a crescent; align the live phase disk over it so the scene shows one moon.
private struct PhotoAlignedMoon: View {
    let phase: MoonPhase
    let size: CGSize

    var body: some View {
        MoonPhaseDisk(phase: phase)
            .frame(width: 22, height: 22)
            .position(x: size.width * 0.865, y: size.height * 0.144)
            .shadow(color: Color(red: 0.67, green: 0.79, blue: 1).opacity(0.14), radius: 6)
            .accessibilityHidden(true)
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
        .overlay(Circle().stroke(Color.white.opacity(0.04 + phase.illuminatedFraction * 0.14), lineWidth: 0.45))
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
    let solarElevationDegrees: Double

    var body: some View {
        Canvas { context, canvasSize in
            let seconds = date.timeIntervalSince1970
            let layers: [(width: CGFloat, heightScale: CGFloat, speed: Double, baseY: CGFloat, opacity: Double)] = [
                (0.43, 0.19, 0.72, 0.16, 0.48),
                (0.35, 0.16, 1.00, 0.27, 0.38),
                (0.52, 0.20, 1.26, 0.10, 0.28)
            ]
            let layerCount = cloudCover < 0.35 ? 1 : (cloudCover < 0.68 ? 2 : layers.count)
            let cloudCount = cloudCover < 0.35 ? 1 : 2
            let daylight = SkyMath.smoothstep(-8, 20, solarElevationDegrees)
            let warmth = 1 - SkyMath.smoothstep(2, 28, solarElevationDegrees)
            for (layerIndex, layer) in layers.prefix(layerCount).enumerated() {
                let width = canvasSize.width * layer.width
                let height = canvasSize.height * (0.05 + cloudCover * 0.018) * layer.heightScale / 0.19
                let period = Double(canvasSize.width + width * 2)
                let bearing = (windDirectionDegrees + 180 + Double(layerIndex - 1) * 9) * Double.pi / 180
                let speed = (2.8 + min(windSpeedKmh, 55) * 0.42) * layer.speed
                let rawX = seconds * speed * sin(bearing) + Double(layerIndex) * 311
                let verticalDrift = seconds * speed * cos(bearing) * 0.045
                let yOffset = CGFloat(verticalDrift.truncatingRemainder(dividingBy: 34))
                let y = canvasSize.height * layer.baseY + yOffset

                for cloudIndex in 0..<cloudCount {
                    let variation = SkyMath.deterministicValue(UInt64(layerIndex + 37), UInt64(cloudIndex + 11))
                    let cloudWidth = width * CGFloat(0.78 + variation * 0.38)
                    let cloudHeight = height * CGFloat(0.84 + variation * 0.26)
                    let cloudPhase = rawX + Double(cloudIndex) * Double(width * 1.12)
                    var wrappedX = cloudPhase.truncatingRemainder(dividingBy: period)
                    if wrappedX < 0 { wrappedX += period }
                    let cloudRect = CGRect(
                        x: CGFloat(wrappedX) - cloudWidth,
                        y: y + CGFloat(variation * 9),
                        width: cloudWidth,
                        height: cloudHeight
                    )
                    let silhouette = cloudSilhouette(in: cloudRect, variation: variation)
                    let cloudAlpha = min(0.34, cloudCover * (0.24 + layer.opacity * 0.20))
                    let cloudColor = Color(
                        red: min(1, 0.54 + daylight * 0.31 + warmth * 0.10),
                        green: min(1, 0.60 + daylight * 0.27 - warmth * 0.09),
                        blue: min(1, 0.69 + daylight * 0.24 - warmth * 0.11)
                    )
                    let upper = cloudColor.opacity(cloudAlpha * 0.76)
                    let middle = cloudColor.opacity(cloudAlpha)
                    let lower = Color(red: 0.24 + daylight * 0.27, green: 0.29 + daylight * 0.31, blue: 0.40 + daylight * 0.32)
                        .opacity(cloudAlpha * 0.73)

                    context.drawLayer { layerContext in
                        layerContext.addFilter(.blur(radius: 5.0))
                        layerContext.fill(
                            silhouette,
                            with: .linearGradient(
                                Gradient(colors: [upper, middle, lower]),
                                startPoint: CGPoint(x: cloudRect.midX, y: cloudRect.minY),
                                endPoint: CGPoint(x: cloudRect.midX, y: cloudRect.maxY)
                            )
                        )
                    }
                }
            }
        }
        .blendMode(.screen)
        .accessibilityHidden(true)
    }

    private func cloudSilhouette(in rect: CGRect, variation: Double) -> Path {
        let x = rect.minX
        let y = rect.minY
        let w = rect.width
        let h = rect.height
        let firstPeak = CGFloat(0.31 + variation * 0.05)
        let secondPeak = CGFloat(0.19 + variation * 0.08)
        let thirdPeak = CGFloat(0.29 + (1 - variation) * 0.06)
        var path = Path()
        path.move(to: CGPoint(x: x, y: y + h * 0.76))
        path.addCurve(
            to: CGPoint(x: x + w * 0.18, y: y + h * firstPeak),
            control1: CGPoint(x: x + w * 0.01, y: y + h * 0.54),
            control2: CGPoint(x: x + w * 0.08, y: y + h * 0.20)
        )
        path.addCurve(
            to: CGPoint(x: x + w * 0.46, y: y + h * secondPeak),
            control1: CGPoint(x: x + w * 0.25, y: y + h * 0.02),
            control2: CGPoint(x: x + w * 0.37, y: y + h * 0.04)
        )
        path.addCurve(
            to: CGPoint(x: x + w * 0.73, y: y + h * thirdPeak),
            control1: CGPoint(x: x + w * 0.56, y: y + h * 0.04),
            control2: CGPoint(x: x + w * 0.64, y: y + h * 0.09)
        )
        path.addCurve(
            to: CGPoint(x: x + w, y: y + h * 0.68),
            control1: CGPoint(x: x + w * 0.83, y: y + h * 0.25),
            control2: CGPoint(x: x + w * 0.97, y: y + h * 0.39)
        )
        path.addLine(to: CGPoint(x: x + w, y: y + h))
        path.addLine(to: CGPoint(x: x, y: y + h))
        path.closeSubpath()
        return path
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
    var forcePreview = false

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
            if forcePreview { return intensity * 0.72 }
            guard let event else { return 0 }
            if event.progress < 0.20 { return intensity * 0.62 }
            if (0.38...0.56).contains(event.progress) { return intensity * 0.42 }
            return 0
        }()

        ZStack {
            Color.white.opacity(strength * 0.13)
            Canvas { context, size in
                guard event != nil || forcePreview else { return }
                let x = size.width * CGFloat(0.40 + (event?.random(2) ?? 0.45) * 0.42)
                let y = size.height * CGFloat(0.10 + (event?.random(3) ?? 0.35) * 0.10)
                var bolt = Path()
                bolt.move(to: CGPoint(x: x, y: y))
                bolt.addLine(to: CGPoint(x: x - size.width * 0.035, y: y + size.height * 0.09))
                bolt.addLine(to: CGPoint(x: x + size.width * 0.006, y: y + size.height * 0.105))
                bolt.addLine(to: CGPoint(x: x - size.width * 0.055, y: y + size.height * 0.23))
                context.stroke(bolt, with: .color(.white.opacity(strength)), style: StrokeStyle(lineWidth: 2, lineCap: .round, lineJoin: .round))
                context.stroke(bolt, with: .color(Color(red: 0.76, green: 0.84, blue: 1).opacity(strength * 0.18)), style: StrokeStyle(lineWidth: 6, lineCap: .round, lineJoin: .round))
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
                gapRange: SkyTrafficCadence.birdsGap,
                durationRange: 13...25,
                longQuietProbability: 0.22,
                longQuietRange: SkyTrafficCadence.birdsLongQuiet
            ) else { return }

            let direction: CGFloat = CGFloat(event.direction)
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
    let showsNavigationLights: Bool

    var body: some View {
        Canvas { context, size in
            guard let event = SkyEventSchedule.activeEvent(
                at: date,
                timeZone: timeZone,
                channel: 0xA1F7,
                gapRange: SkyTrafficCadence.aircraftGap,
                durationRange: 30...58,
                longQuietProbability: 0.20,
                longQuietRange: SkyTrafficCadence.aircraftLongQuiet
            ) else { return }

            let lineColor = showsNavigationLights ? Color.white.opacity(0.80) : Color(red: 0.14, green: 0.18, blue: 0.22).opacity(0.46)
            var aircraft: [(direction: CGFloat, pathOffset: Double, progress: Double, scale: CGFloat)] = [
                (CGFloat(event.direction), event.pathOffset, event.progress, CGFloat(0.62 + event.random(4) * 0.62))
            ]
            // A sparse, deterministic opposing crossing adds realism without making the sky busy.
            if event.random(6) < 0.22 {
                let secondaryProgress = (event.progress - 0.16) / 0.68
                if (0...1).contains(secondaryProgress) {
                    aircraft.append((-CGFloat(event.direction), -event.pathOffset * 0.72, secondaryProgress,
                                     CGFloat(0.48 + event.random(7) * 0.42)))
                }
            }

            let travel = size.width + 48
            for (aircraftIndex, plane) in aircraft.enumerated() {
                let x = plane.direction > 0
                    ? -24 + CGFloat(plane.progress) * travel
                    : size.width + 24 - CGFloat(plane.progress) * travel
                let startY = size.height * CGFloat(0.12 + (plane.pathOffset + 1) * 0.10)
                let curve = CGFloat(plane.pathOffset) * size.height * 0.045
                let y = startY + sin(plane.progress * .pi) * curve
                let length = 12 * plane.scale
                var fuselage = Path()
                fuselage.move(to: CGPoint(x: x - plane.direction * length * 0.58, y: y))
                fuselage.addLine(to: CGPoint(x: x + plane.direction * length * 0.58, y: y))
                context.stroke(fuselage, with: .color(lineColor), style: StrokeStyle(lineWidth: 1.15 * plane.scale, lineCap: .round))

                var wings = Path()
                wings.move(to: CGPoint(x: x - plane.direction * length * 0.10, y: y - 3.6 * plane.scale))
                wings.addLine(to: CGPoint(x: x + plane.direction * length * 0.14, y: y + 2.7 * plane.scale))
                context.stroke(wings, with: .color(lineColor.opacity(0.88)), style: StrokeStyle(lineWidth: 1.0 * plane.scale, lineCap: .round))

                var tail = Path()
                tail.move(to: CGPoint(x: x - plane.direction * length * 0.38, y: y - 1.8 * plane.scale))
                tail.addLine(to: CGPoint(x: x - plane.direction * length * 0.28, y: y + 1.6 * plane.scale))
                context.stroke(tail, with: .color(lineColor.opacity(0.82)), style: StrokeStyle(lineWidth: 0.9 * plane.scale, lineCap: .round))

                if showsNavigationLights {
                    // Red/green position lights stay steady; the white anti-collision strobe
                    // flashes independently so the aircraft reads naturally at a distance.
                    let redPoint = CGPoint(x: x - plane.direction * length * 0.04, y: y - 3.8 * plane.scale)
                    let greenPoint = CGPoint(x: x + plane.direction * length * 0.10, y: y + 2.2 * plane.scale)
                    let red = Path(ellipseIn: CGRect(x: redPoint.x - 1.15 * plane.scale, y: redPoint.y - 1.15 * plane.scale, width: 2.3 * plane.scale, height: 2.3 * plane.scale))
                    let green = Path(ellipseIn: CGRect(x: greenPoint.x - 1.05 * plane.scale, y: greenPoint.y - 1.05 * plane.scale, width: 2.1 * plane.scale, height: 2.1 * plane.scale))
                    context.fill(red, with: .color(Color.red.opacity(0.94)))
                    context.fill(green, with: .color(Color.green.opacity(0.86)))

                    let strobePhase = sin(date.timeIntervalSince1970 * 2.35 + event.random(UInt64(5 + aircraftIndex)) * 6.0)
                    if strobePhase > 0.72 {
                        let strobePoint = CGPoint(x: x + plane.direction * length * 0.42, y: y - 0.4 * plane.scale)
                        let glow = Path(ellipseIn: CGRect(x: strobePoint.x - 2.6 * plane.scale, y: strobePoint.y - 2.6 * plane.scale, width: 5.2 * plane.scale, height: 5.2 * plane.scale))
                        let strobe = Path(ellipseIn: CGRect(x: strobePoint.x - 1.25 * plane.scale, y: strobePoint.y - 1.25 * plane.scale, width: 2.5 * plane.scale, height: 2.5 * plane.scale))
                        context.fill(glow, with: .color(Color.white.opacity(0.22)))
                        context.fill(strobe, with: .color(Color.white.opacity(0.98)))
                    }
                }
            }
        }
        .blur(radius: 0.12)
        .accessibilityHidden(true)
    }
}

private typealias ScheduledSkyEvent = SkyTrafficEvent

private enum SkyEventSchedule {
    static func activeEvent(at date: Date, timeZone: TimeZone, channel: UInt64,
                            gapRange: ClosedRange<Double>, durationRange: ClosedRange<Double>,
                            longQuietProbability: Double, longQuietRange: ClosedRange<Double>) -> ScheduledSkyEvent? {
        SkyTrafficModel.activeEvent(at: date, timeZone: timeZone, channel: channel,
                                     gapRange: gapRange, durationRange: durationRange,
                                     longQuietProbability: longQuietProbability, longQuietRange: longQuietRange)
    }
}

#if targetEnvironment(simulator)
struct SkyPreviewConfiguration {
    let date: Date?
    let condition: WeatherCondition?
    let cloudCoverPercent: Int?
    let label: String?

    init(arguments: [String]) {
        let timeName = arguments.value(after: "-sky-preview-time")
        let seasonName = arguments.value(after: "-sky-preview-season") ?? "summer"
        let weatherName = arguments.value(after: "-sky-preview-weather")
        let dates: [String: String] = [
            "spring": "03-21", "summer": "06-21", "autumn": "09-21", "winter": "12-21"
        ]
        let times: [String: String] = [
            "night": "01:00", "dawn": "05:00", "morning": "08:00",
            "noon": "12:30", "sunset": "19:30", "twilight": "21:00"
        ]
        if let monthDay = dates[seasonName], let selectedTime = timeName {
            let formatter = ISO8601DateFormatter()
            formatter.formatOptions = [.withInternetDateTime]
            let dayStart = formatter.date(from: "2026-\(monthDay)T00:00:00+03:00")
            switch selectedTime {
            case "dawn": date = dayStart.flatMap { Self.crossingDate(on: $0, elevation: -6, ascending: true) }
            case "sunset": date = dayStart.flatMap { Self.crossingDate(on: $0, elevation: -0.833, ascending: false) }
            case "twilight": date = dayStart.flatMap { Self.crossingDate(on: $0, elevation: -8, ascending: false) }
            case let fixedTime where times[fixedTime] != nil:
                date = formatter.date(from: "2026-\(monthDay)T\(times[fixedTime]!):00+03:00")
            default: date = nil
            }
        } else {
            date = nil
        }
        switch weatherName {
        case "clear": condition = .clear; cloudCoverPercent = 4
        case "partlyCloudy": condition = .partlyCloudy; cloudCoverPercent = 42
        case "cloudy": condition = .cloudy; cloudCoverPercent = 86
        case "fog": condition = .fog; cloudCoverPercent = 76
        case "rain": condition = .rain; cloudCoverPercent = 88
        case "snow": condition = .snow; cloudCoverPercent = 92
        case "thunderstorm": condition = .thunderstorm; cloudCoverPercent = 100
        default: condition = nil; cloudCoverPercent = nil
        }
        if let timeName, let weatherName, arguments.contains("-sky-preview-season") {
            let weatherTitle = weatherName == "partlyCloudy" ? "PARTLY CLOUDY" : weatherName.uppercased()
            label = "\(seasonName.uppercased()) · \(timeName.uppercased()) · \(weatherTitle)"
        } else {
            label = nil
        }
    }

    private static func crossingDate(on dayStart: Date, elevation target: Double, ascending: Bool) -> Date? {
        let step: TimeInterval = 60
        var previousDate = dayStart
        var previous = SolarPositionCalculator.position(at: previousDate).elevationDegrees
        for offset in stride(from: step, through: 86_400, by: step) {
            let currentDate = dayStart.addingTimeInterval(offset)
            let current = SolarPositionCalculator.position(at: currentDate).elevationDegrees
            let crossed = ascending
                ? previous < target && current >= target
                : previous > target && current <= target
            if crossed {
                var low = previousDate
                var high = currentDate
                for _ in 0..<7 {
                    let middle = low.addingTimeInterval(high.timeIntervalSince(low) / 2)
                    let value = SolarPositionCalculator.position(at: middle).elevationDegrees
                    if ascending ? value < target : value > target {
                        low = middle
                    } else {
                        high = middle
                    }
                }
                return low.addingTimeInterval(high.timeIntervalSince(low) / 2)
            }
            previousDate = currentDate
            previous = current
        }
        return nil
    }
}

private extension Array where Element == String {
    func value(after key: String) -> String? {
        guard let index = firstIndex(of: key), index + 1 < count else { return nil }
        return self[index + 1]
    }
}
#endif
