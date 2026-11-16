import SwiftUI

struct PrayerRow: View {
    let prayer: Prayer
    let displayTime: String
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
        HStack(spacing: 10) {
            Image(systemName: symbol)
                .font(.system(size: 16, weight: .medium))
                .foregroundStyle(isNext ? Color(red: 1.0, green: 0.80, blue: 0.51) : .white.opacity(0.64))
                .frame(width: 21)

            Text(AppLanguage.prayerName(prayer.name))
                .font(.system(size: 16, weight: isNext ? .semibold : .medium, design: .rounded))
                .foregroundStyle(.white.opacity(isNext ? 1.0 : 0.84))

            if isNext {
                Text("NEXT")
                    .font(.system(size: 9, weight: .bold, design: .rounded))
                    .tracking(0.8)
                    .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.62))
                    .padding(.horizontal, 7)
                    .padding(.vertical, 4)
                    .background(Color.white.opacity(0.10), in: Capsule())
            }

            Spacer()

            Text(displayTime)
                .font(.system(size: 16, weight: isNext ? .semibold : .medium, design: .rounded).monospacedDigit())
                .foregroundStyle(.white.opacity(isNext ? 1.0 : 0.86))
        }
        .padding(.vertical, 10)
        .padding(.horizontal, 10)
        .background {
            if isNext {
                RoundedRectangle(cornerRadius: 13, style: .continuous)
                    .fill(Color.white.opacity(0.10))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(AppLanguage.prayerName(prayer.name)), \(displayTime)\(isNext ? AppLanguage.text(english: ", next prayer", arabic: ", الصلاة التالية") : "")")
        .accessibilityIdentifier("prayer-row-\(prayer.name)")
    }
}
