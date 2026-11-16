import SwiftUI

struct PrayerRow: View {
    let prayer: Prayer
    let isNext: Bool

    private var symbol: String {
        switch prayer.name {
        case "Fajr": return "sunrise.fill"
        case "Dhuhr": return "sun.max.fill"
        case "Asr": return "sun.horizon.fill"
        case "Maghrib": return "sunset.fill"
        default: return "moon.stars.fill"
        }
    }

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: symbol)
                .font(.system(size: 15, weight: .medium))
                .foregroundStyle(isNext ? Color(red: 1.0, green: 0.80, blue: 0.51) : .white.opacity(0.68))
                .frame(width: 23)

            Text(prayer.name)
                .font(.system(size: 15, weight: isNext ? .semibold : .medium, design: .rounded))
                .foregroundStyle(.white.opacity(isNext ? 1.0 : 0.82))

            if isNext {
                Text("NEXT")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(1)
                    .foregroundStyle(Color(red: 1.0, green: 0.82, blue: 0.59))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.10), in: Capsule())
            }

            Spacer()

            Text(prayer.time)
                .font(.system(size: 15, weight: isNext ? .semibold : .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(.white.opacity(isNext ? 1.0 : 0.82))
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 10)
        .background {
            if isNext {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color.white.opacity(0.09))
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(prayer.name), \(prayer.time)\(isNext ? ", next prayer" : "")")
    }
}
