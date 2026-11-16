import SwiftUI
import Combine

struct ContentView: View {
    @EnvironmentObject private var viewModel: PrayerViewModel
    private let minuteTicker = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            BridgeScene()

            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {
                    header
                    nextPrayerCard
                    weatherCard
                    prayerTimesCard
                    footer
                }
                .padding(.horizontal, 20)
                .padding(.top, 12)
                .padding(.bottom, 34)
            }
            .refreshable {
                await viewModel.refresh()
            }
        }
        .task {
            await viewModel.refresh()
        }
        .onReceive(minuteTicker) { _ in
            viewModel.tick()
        }
    }

    private var formattedDate: String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US")
        formatter.timeZone = TimeZone(identifier: "Asia/Baghdad") ?? .current
        formatter.dateFormat = "EEEE, MMMM d"
        return formatter.string(from: Date())
    }

    private var header: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 5) {
                Text("ZAKHO, IRAQ")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .tracking(2.4)
                    .foregroundStyle(.white.opacity(0.82))

                Text(formattedDate)
                    .font(.system(size: 15, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.91))
            }

            Spacer()

            Button {
                Task { await viewModel.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 15, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(.ultraThinMaterial, in: Circle())
            }
            .accessibilityLabel("Refresh prayer times and weather")
        }
        .padding(.top, 6)
    }

    private var nextPrayerCard: some View {
        VStack(alignment: .leading, spacing: 11) {
            HStack(spacing: 8) {
                Circle()
                    .fill(Color(red: 1.0, green: 0.78, blue: 0.49))
                    .frame(width: 7, height: 7)
                Text("NEXT PRAYER")
                    .font(.system(size: 11, weight: .bold, design: .rounded))
                    .tracking(2)
                    .foregroundStyle(.white.opacity(0.76))
            }

            Text(viewModel.nextPrayerName)
                .font(.system(size: 48, weight: .semibold, design: .rounded))
                .minimumScaleFactor(0.75)
                .lineLimit(1)
                .foregroundStyle(.white)

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                Text(viewModel.countdown)
                    .font(.system(size: 18, weight: .medium, design: .rounded))
                    .foregroundStyle(Color(red: 1.0, green: 0.82, blue: 0.59))
                Text("until \(viewModel.nextPrayerName)  ·  \(viewModel.nextPrayerTime)")
                    .font(.system(size: 13, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.75))
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
        }
        .padding(.horizontal, 21)
        .padding(.vertical, 21)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 25, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 25, style: .continuous)
                .strokeBorder(.white.opacity(0.15), lineWidth: 1)
        }
    }

    private var weatherCard: some View {
        HStack(spacing: 14) {
            Image(systemName: viewModel.weather?.condition.symbol ?? "cloud.sun.fill")
                .symbolRenderingMode(.hierarchical)
                .font(.system(size: 25, weight: .medium))
                .foregroundStyle(Color(red: 1.0, green: 0.83, blue: 0.59))
                .frame(width: 44, height: 44)
                .background(.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 15, style: .continuous))

            VStack(alignment: .leading, spacing: 3) {
                Text(viewModel.weather?.condition.title ?? "Weather in Zakho")
                    .font(.system(size: 15, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                Text("The scene changes with local skies")
                    .font(.system(size: 12, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.64))
            }

            Spacer(minLength: 8)

            if let weather = viewModel.weather {
                Text("\(weather.temperatureCelsius)°")
                    .font(.system(size: 27, weight: .medium, design: .rounded))
                    .foregroundStyle(.white)
                    .contentTransition(.numericText())
            } else if viewModel.isLoading {
                ProgressView().tint(.white)
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 13)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 21, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 21, style: .continuous)
                .strokeBorder(.white.opacity(0.12), lineWidth: 1)
        }
    }

    private var prayerTimesCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text("DAILY PRAYERS")
                        .font(.system(size: 11, weight: .bold, design: .rounded))
                        .tracking(2)
                        .foregroundStyle(.white.opacity(0.68))
                    Text("Prayer times")
                        .font(.system(size: 21, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                }
                Spacer()
                Text("ZAKHO")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(1.5)
                    .foregroundStyle(.white.opacity(0.65))
            }
            .padding(.bottom, 2)

            if viewModel.prayers.isEmpty && viewModel.isLoading {
                HStack(spacing: 10) {
                    ProgressView().tint(.white)
                    Text("Loading prayer times…")
                        .font(.system(size: 14, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.77))
                }
                .padding(.vertical, 10)
            } else if viewModel.prayers.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text(viewModel.errorMessage ?? "Prayer times are temporarily unavailable.")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.78))
                    Button("Try again") {
                        Task { await viewModel.refresh() }
                    }
                    .font(.system(size: 14, weight: .semibold, design: .rounded))
                    .tint(Color(red: 1.0, green: 0.82, blue: 0.59))
                }
            } else {
                ForEach(viewModel.prayers) { prayer in
                    PrayerRow(prayer: prayer, isNext: prayer.name == viewModel.nextPrayerName)
                }
            }
        }
        .padding(18)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 24, style: .continuous)
                .strokeBorder(.white.opacity(0.13), lineWidth: 1)
        }
    }

    @ViewBuilder
    private var footer: some View {
        VStack(spacing: 7) {
            Text("Inspired by the Dalal Bridge and the river of Zakho")
                .font(.system(size: 12, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.80))
            Text("Prayer calculations: AlAdhan  ·  Weather: Open-Meteo")
                .font(.system(size: 10, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.58))
        }
        .frame(maxWidth: .infinity)
        .multilineTextAlignment(.center)
        .padding(.top, 2)

        if let message = viewModel.errorMessage, !viewModel.prayers.isEmpty {
            Text(message)
                .font(.system(size: 11, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.72))
                .frame(maxWidth: .infinity)
                .multilineTextAlignment(.center)
        }
    }
}
