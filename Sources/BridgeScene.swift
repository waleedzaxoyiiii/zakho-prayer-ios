import SwiftUI

struct BridgeScene: View {
    @EnvironmentObject private var viewModel: PrayerViewModel

    var body: some View {
        TimelineView(.periodic(from: .now, by: 300)) { timeline in
            let palette = ScenePalette(
                date: timeline.date,
                condition: viewModel.weather?.condition,
                isDay: viewModel.weather?.isDay
            )

            GeometryReader { geometry in
                ZStack {
                    LinearGradient(
                        colors: [palette.skyTop, palette.skyBottom],
                        startPoint: .top,
                        endPoint: .bottom
                    )

                    Canvas { context, size in
                        Self.drawScene(context: &context, size: size, palette: palette)
                    }

                    LinearGradient(
                        stops: [
                            .init(color: .clear, location: 0.28),
                            .init(color: Color.black.opacity(0.16), location: 0.64),
                            .init(color: Color.black.opacity(0.54), location: 1.0)
                        ],
                        startPoint: .top,
                        endPoint: .bottom
                    )
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
        .accessibilityHidden(true)
    }

    private static func drawScene(context: inout GraphicsContext, size: CGSize, palette: ScenePalette) {
        let width = size.width
        let height = size.height

        if palette.isNight {
            for index in 0..<34 {
                let x = CGFloat((index * 73 + 29) % 997) / 997 * width
                let y = CGFloat((index * 47 + 13) % 431) / 431 * height * 0.43
                let diameter: CGFloat = index.isMultiple(of: 5) ? 2.8 : 1.7
                let star = Path(ellipseIn: CGRect(x: x, y: y, width: diameter, height: diameter))
                context.fill(star, with: .color(Color.white.opacity(index.isMultiple(of: 3) ? 0.8 : 0.46)))
            }
        } else {
            let sunRect = CGRect(x: width * 0.72, y: height * 0.14, width: 56, height: 56)
            let sun = Path(ellipseIn: sunRect)
            context.fill(sun, with: .color(palette.sunColor.opacity(0.83)))
            let halo = Path(ellipseIn: sunRect.insetBy(dx: -18, dy: -18))
            context.fill(halo, with: .color(palette.sunColor.opacity(0.11)))
        }

        if palette.showClouds {
            drawCloud(context: &context, x: width * 0.22, y: height * 0.23, scale: 0.92, opacity: palette.cloudOpacity)
            drawCloud(context: &context, x: width * 0.68, y: height * 0.34, scale: 0.66, opacity: palette.cloudOpacity * 0.82)
        }

        var distantRidge = Path()
        distantRidge.move(to: CGPoint(x: 0, y: height * 0.57))
        distantRidge.addCurve(to: CGPoint(x: width * 0.48, y: height * 0.51), control1: CGPoint(x: width * 0.13, y: height * 0.40), control2: CGPoint(x: width * 0.29, y: height * 0.62))
        distantRidge.addCurve(to: CGPoint(x: width, y: height * 0.55), control1: CGPoint(x: width * 0.68, y: height * 0.39), control2: CGPoint(x: width * 0.84, y: height * 0.48))
        distantRidge.addLine(to: CGPoint(x: width, y: height * 0.72))
        distantRidge.addLine(to: CGPoint(x: 0, y: height * 0.72))
        distantRidge.closeSubpath()
        context.fill(distantRidge, with: .color(palette.distantRidge))

        var leftCliff = Path()
        leftCliff.move(to: CGPoint(x: 0, y: height * 0.48))
        leftCliff.addCurve(to: CGPoint(x: width * 0.26, y: height * 0.67), control1: CGPoint(x: width * 0.04, y: height * 0.50), control2: CGPoint(x: width * 0.15, y: height * 0.54))
        leftCliff.addLine(to: CGPoint(x: width * 0.24, y: height))
        leftCliff.addLine(to: CGPoint(x: 0, y: height))
        leftCliff.closeSubpath()
        context.fill(leftCliff, with: .color(palette.cliff))

        var rightCliff = Path()
        rightCliff.move(to: CGPoint(x: width, y: height * 0.46))
        rightCliff.addCurve(to: CGPoint(x: width * 0.74, y: height * 0.66), control1: CGPoint(x: width * 0.95, y: height * 0.51), control2: CGPoint(x: width * 0.84, y: height * 0.55))
        rightCliff.addLine(to: CGPoint(x: width * 0.78, y: height))
        rightCliff.addLine(to: CGPoint(x: width, y: height))
        rightCliff.closeSubpath()
        context.fill(rightCliff, with: .color(palette.cliff))

        var river = Path()
        river.move(to: CGPoint(x: 0, y: height * 0.66))
        river.addCurve(to: CGPoint(x: width, y: height * 0.65), control1: CGPoint(x: width * 0.25, y: height * 0.70), control2: CGPoint(x: width * 0.74, y: height * 0.62))
        river.addLine(to: CGPoint(x: width, y: height))
        river.addLine(to: CGPoint(x: 0, y: height))
        river.closeSubpath()
        context.fill(
            river,
            with: .linearGradient(
                Gradient(colors: [palette.riverTop, palette.riverBottom]),
                startPoint: CGPoint(x: 0, y: height * 0.64),
                endPoint: CGPoint(x: 0, y: height)
            )
        )

        for index in 0..<8 {
            let y = height * (0.74 + CGFloat(index) * 0.034)
            var ripple = Path()
            ripple.move(to: CGPoint(x: width * (0.12 + CGFloat(index % 3) * 0.08), y: y))
            ripple.addCurve(
                to: CGPoint(x: width * (0.54 + CGFloat(index % 2) * 0.11), y: y + 2),
                control1: CGPoint(x: width * 0.29, y: y - 3),
                control2: CGPoint(x: width * 0.39, y: y + 4)
            )
            context.stroke(ripple, with: .color(palette.reflection.opacity(0.38)), lineWidth: 1.2)
        }

        drawBridge(context: &context, width: width, height: height, palette: palette)

        if palette.isRainy {
            for index in 0..<70 {
                let x = CGFloat((index * 41 + 17) % 997) / 997 * width
                let y = CGFloat((index * 67 + 19) % 887) / 887 * height
                var drop = Path()
                drop.move(to: CGPoint(x: x, y: y))
                drop.addLine(to: CGPoint(x: x - 7, y: y + 17))
                context.stroke(drop, with: .color(Color.white.opacity(0.22)), lineWidth: 1)
            }
        }
    }

    private static func drawCloud(context: inout GraphicsContext, x: CGFloat, y: CGFloat, scale: CGFloat, opacity: Double) {
        var cloud = Path()
        cloud.addEllipse(in: CGRect(x: x, y: y + 10 * scale, width: 64 * scale, height: 30 * scale))
        cloud.addEllipse(in: CGRect(x: x + 13 * scale, y: y, width: 36 * scale, height: 38 * scale))
        cloud.addEllipse(in: CGRect(x: x + 34 * scale, y: y + 7 * scale, width: 38 * scale, height: 32 * scale))
        context.fill(cloud, with: .color(Color.white.opacity(opacity)))
    }

    private static func drawBridge(context: inout GraphicsContext, width: CGFloat, height: CGFloat, palette: ScenePalette) {
        let left = width * 0.075
        let right = width * 0.925
        let top = height * 0.555
        let foot = height * 0.705

        var bridge = Path()
        bridge.move(to: CGPoint(x: left, y: top))
        bridge.addLine(to: CGPoint(x: right, y: top))
        bridge.addLine(to: CGPoint(x: right, y: foot))
        bridge.addQuadCurve(to: CGPoint(x: left, y: foot), control: CGPoint(x: width * 0.5, y: height * 0.575))
        bridge.closeSubpath()
        context.fill(bridge, with: .color(palette.bridgeStone))

        var parapet = Path()
        parapet.move(to: CGPoint(x: left, y: top))
        parapet.addLine(to: CGPoint(x: right, y: top))
        context.stroke(parapet, with: .color(palette.bridgeHighlight), lineWidth: 5)

        var blockLines = Path()
        for index in 1..<13 {
            let x = left + (right - left) * CGFloat(index) / 13
            blockLines.move(to: CGPoint(x: x, y: top + 7))
            blockLines.addLine(to: CGPoint(x: x, y: top + 22))
        }
        blockLines.move(to: CGPoint(x: left + width * 0.04, y: top + 28))
        blockLines.addQuadCurve(to: CGPoint(x: right - width * 0.04, y: top + 28), control: CGPoint(x: width * 0.5, y: height * 0.61))
        context.stroke(blockLines, with: .color(palette.stoneLine.opacity(0.68)), lineWidth: 1.1)

        var piers = Path()
        for x in [left + width * 0.055, right - width * 0.055] {
            piers.addRoundedRect(
                in: CGRect(x: x - 7, y: top + 25, width: 14, height: height * 0.105),
                cornerSize: CGSize(width: 3, height: 3)
            )
        }
        context.fill(piers, with: .color(palette.bridgeStone.opacity(0.92)))
    }
}

private struct ScenePalette {
    var skyTop: Color
    var skyBottom: Color
    let distantRidge: Color
    let cliff: Color
    let riverTop: Color
    let riverBottom: Color
    let reflection: Color
    let bridgeStone: Color
    let bridgeHighlight: Color
    let stoneLine: Color
    let sunColor: Color
    let cloudOpacity: Double
    let isNight: Bool
    let isRainy: Bool
    let showClouds: Bool

    init(date: Date, condition: WeatherCondition?, isDay: Bool?) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Asia/Baghdad") ?? .current
        let hour = calendar.component(.hour, from: date)

        let night = isDay.map { !$0 } ?? (hour < 5 || hour >= 20)
        isNight = night

        if night {
            skyTop = Color(red: 0.035, green: 0.08, blue: 0.18)
            skyBottom = Color(red: 0.16, green: 0.25, blue: 0.36)
            sunColor = Color(red: 0.79, green: 0.85, blue: 0.96)
        } else if (5..<8).contains(hour) {
            skyTop = Color(red: 0.31, green: 0.40, blue: 0.59)
            skyBottom = Color(red: 0.93, green: 0.57, blue: 0.39)
            sunColor = Color(red: 1.0, green: 0.78, blue: 0.53)
        } else if (16..<20).contains(hour) {
            skyTop = Color(red: 0.29, green: 0.38, blue: 0.58)
            skyBottom = Color(red: 0.91, green: 0.48, blue: 0.32)
            sunColor = Color(red: 1.0, green: 0.75, blue: 0.46)
        } else {
            skyTop = Color(red: 0.21, green: 0.47, blue: 0.68)
            skyBottom = Color(red: 0.62, green: 0.76, blue: 0.78)
            sunColor = Color(red: 1.0, green: 0.88, blue: 0.63)
        }

        distantRidge = night ? Color(red: 0.12, green: 0.20, blue: 0.28) : Color(red: 0.32, green: 0.43, blue: 0.42)
        cliff = night ? Color(red: 0.09, green: 0.15, blue: 0.19) : Color(red: 0.22, green: 0.31, blue: 0.29)
        riverTop = night ? Color(red: 0.10, green: 0.25, blue: 0.34) : Color(red: 0.18, green: 0.49, blue: 0.57)
        riverBottom = night ? Color(red: 0.04, green: 0.11, blue: 0.18) : Color(red: 0.07, green: 0.27, blue: 0.37)
        reflection = night ? Color(red: 0.58, green: 0.72, blue: 0.85) : Color(red: 0.89, green: 0.81, blue: 0.65)
        bridgeStone = night ? Color(red: 0.42, green: 0.46, blue: 0.48) : Color(red: 0.71, green: 0.64, blue: 0.53)
        bridgeHighlight = night ? Color(red: 0.63, green: 0.66, blue: 0.68) : Color(red: 0.87, green: 0.79, blue: 0.64)
        stoneLine = night ? Color(red: 0.25, green: 0.29, blue: 0.31) : Color(red: 0.44, green: 0.39, blue: 0.33)

        switch condition {
        case .some(.cloudy), .some(.fog):
            skyTop = Color(red: 0.31, green: 0.39, blue: 0.49)
            skyBottom = Color(red: 0.52, green: 0.60, blue: 0.63)
            cloudOpacity = 0.42
            isRainy = false
            showClouds = true
        case .some(.partlyCloudy):
            cloudOpacity = 0.30
            isRainy = false
            showClouds = true
        case .some(.rain), .some(.thunderstorm):
            skyTop = Color(red: 0.15, green: 0.22, blue: 0.32)
            skyBottom = Color(red: 0.34, green: 0.42, blue: 0.48)
            cloudOpacity = 0.53
            isRainy = true
            showClouds = true
        case .some(.snow):
            skyTop = Color(red: 0.31, green: 0.39, blue: 0.49)
            skyBottom = Color(red: 0.52, green: 0.60, blue: 0.63)
            cloudOpacity = 0.53
            isRainy = false
            showClouds = true
        default:
            cloudOpacity = 0.24
            isRainy = false
            showClouds = false
        }
    }
}
