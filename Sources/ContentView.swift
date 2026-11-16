import SwiftUI
import Combine
import WidgetKit

struct ContentView: View {
    @EnvironmentObject private var viewModel: PrayerViewModel
    @State private var isShowingSettings = false
    @AppStorage("prayer.24Hour") private var uses24HourClock = true
    private let minuteTicker = Timer.publish(every: 60, on: .main, in: .common).autoconnect()

    var body: some View {
        GeometryReader { geometry in
            ZStack {
                Color.black.ignoresSafeArea()
                BridgeScene()
                    .frame(width: geometry.size.width, height: geometry.size.height)
                    .ignoresSafeArea()

                ScrollView(showsIndicators: false) {
                    VStack(alignment: .leading, spacing: 13) {
                        header
                        nextPrayerCard
                        weatherCard
                        prayerTimesCard
                        footer
                    }
                    .padding(.horizontal, 18)
                    .padding(.top, 7)
                    .padding(.bottom, 24)
                    .frame(maxWidth: 560)
                    .frame(maxWidth: .infinity)
                }
                .refreshable {
                    await viewModel.refresh()
                }
                .frame(width: geometry.size.width, height: geometry.size.height)
            }
            .frame(width: geometry.size.width, height: geometry.size.height)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color.black.ignoresSafeArea())
        .task {
            await viewModel.refresh()
        }
        .onReceive(minuteTicker) { _ in
            viewModel.tick()
        }
        .onChange(of: uses24HourClock) { _ in
            viewModel.tick()
        }
        .fullScreenCover(isPresented: $isShowingSettings) {
            SettingsView()
                .environmentObject(viewModel)
                .preferredColorScheme(.dark)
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
        HStack(spacing: 11) {
            Image("BrandMark")
                .resizable()
                .scaledToFill()
                .frame(width: 42, height: 42)
                .clipShape(RoundedRectangle(cornerRadius: 13, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: 13, style: .continuous)
                        .strokeBorder(.white.opacity(0.20), lineWidth: 1)
                }
                .accessibilityHidden(true)

            VStack(alignment: .leading, spacing: 3) {
                Text("ZAKHO PRAYER")
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .tracking(2.1)
                    .foregroundStyle(.white)
                Text("DALAL BRIDGE  ·  ZAKHO, IRAQ")
                    .font(.system(size: 9, weight: .semibold, design: .rounded))
                    .tracking(1.1)
                    .foregroundStyle(.white.opacity(0.70))
            }

            Spacer(minLength: 6)

            Button {
                isShowingSettings = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 16, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 42, height: 42)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().strokeBorder(.white.opacity(0.16), lineWidth: 1))
            }
            .accessibilityLabel("Open prayer and scene settings")
        }
        .padding(.top, 4)
    }

    private var nextPrayerCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Circle()
                    .fill(Color(red: 0.98, green: 0.76, blue: 0.43))
                    .frame(width: 7, height: 7)
                Text("NEXT PRAYER")
                    .font(.system(size: 10, weight: .bold, design: .rounded))
                    .tracking(2)
                    .foregroundStyle(.white.opacity(0.78))
                Spacer()
                Text(viewModel.nextPrayerTime)
                    .font(.system(size: 12, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.white)
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(.white.opacity(0.13), in: Capsule())
            }

            HStack(alignment: .bottom, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(viewModel.nextPrayerName)
                        .font(.system(size: 42, weight: .semibold, design: .rounded))
                        .minimumScaleFactor(0.76)
                        .lineLimit(1)
                        .foregroundStyle(.white)
                    Text(formattedDate)
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.72))
                }
                Spacer(minLength: 4)
                VStack(alignment: .trailing, spacing: 4) {
                    Text("TIME LEFT")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .tracking(1.4)
                        .foregroundStyle(.white.opacity(0.62))
                    Text(viewModel.countdown)
                        .font(.system(size: 16, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.62))
                        .minimumScaleFactor(0.8)
                        .lineLimit(1)
                }
            }

            GeometryReader { geometry in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.15))
                    Capsule()
                        .fill(LinearGradient(colors: [Color(red: 0.94, green: 0.65, blue: 0.37), Color(red: 1.0, green: 0.86, blue: 0.61)], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(5, geometry.size.width * viewModel.prayerProgress))
                }
            }
            .frame(height: 3)
        }
        .padding(.horizontal, 17)
        .padding(.vertical, 15)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 23, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 23, style: .continuous)
                .strokeBorder(.white.opacity(0.17), lineWidth: 1)
        }
    }

    private var weatherCard: some View {
        HStack(spacing: 10) {
            Image(systemName: viewModel.weather?.condition.symbol ?? "cloud.sun.fill")
                .symbolRenderingMode(.hierarchical)
                .font(.system(size: 19, weight: .medium))
                .foregroundStyle(Color(red: 1.0, green: 0.84, blue: 0.61))
                .frame(width: 34, height: 34)
                .background(.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 11, style: .continuous))

            VStack(alignment: .leading, spacing: 2) {
                Text(viewModel.weather?.condition.title ?? "Weather in Zakho")
                    .font(.system(size: 13, weight: .semibold, design: .rounded))
                    .foregroundStyle(.white)
                Text("Next-prayer scene · live weather")
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.66))
            }

            Spacer(minLength: 4)

            if let weather = viewModel.weather {
                Text("\(weather.temperatureCelsius)°")
                    .font(.system(size: 24, weight: .medium, design: .rounded))
                    .foregroundStyle(.white)
            } else if viewModel.isLoading {
                ProgressView().tint(.white)
            }

            Button {
                Task { await viewModel.refresh() }
            } label: {
                Image(systemName: "arrow.clockwise")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.83))
                    .frame(width: 30, height: 30)
                    .background(.white.opacity(0.09), in: Circle())
            }
            .accessibilityLabel("Refresh prayer times and weather")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 9)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 18, style: .continuous)
                .strokeBorder(.white.opacity(0.14), lineWidth: 1)
        }
    }

    private var prayerTimesCard: some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 3) {
                    Text("TODAY IN ZAKHO")
                        .font(.system(size: 9, weight: .bold, design: .rounded))
                        .tracking(1.8)
                        .foregroundStyle(.white.opacity(0.66))
                    Text("Prayer times")
                        .font(.system(size: 19, weight: .semibold, design: .rounded))
                        .foregroundStyle(.white)
                }
                Spacer()
                Text("BAGHDAD TIME")
                    .font(.system(size: 8, weight: .bold, design: .rounded))
                    .tracking(1.2)
                    .foregroundStyle(.white.opacity(0.60))
            }
            .padding(.bottom, 2)

            if viewModel.prayers.isEmpty && viewModel.isLoading {
                HStack(spacing: 9) {
                    ProgressView().tint(.white)
                    Text("Loading prayer times…")
                        .font(.system(size: 13, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.78))
                }
                .padding(.vertical, 12)
            } else if viewModel.prayers.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(viewModel.errorMessage ?? "Prayer times are temporarily unavailable.")
                        .font(.system(size: 12, weight: .medium, design: .rounded))
                        .foregroundStyle(.white.opacity(0.78))
                    Button("Try again") { Task { await viewModel.refresh() } }
                        .font(.system(size: 13, weight: .semibold, design: .rounded))
                        .tint(Color(red: 1.0, green: 0.82, blue: 0.59))
                }
                .padding(.vertical, 8)
            } else {
                ForEach(viewModel.prayers) { prayer in
                    PrayerRow(
                        prayer: prayer,
                        displayTime: viewModel.displayTime(prayer.time, use24HourClock: uses24HourClock),
                        isNext: prayer.name == viewModel.nextPrayerName
                    )
                }
            }
        }
        .padding(14)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 22, style: .continuous)
                .strokeBorder(.white.opacity(0.15), lineWidth: 1)
        }
    }

    @ViewBuilder
    private var footer: some View {
        VStack(spacing: 4) {
            if let message = viewModel.errorMessage, !viewModel.prayers.isEmpty {
                Text(message)
                    .font(.system(size: 10, weight: .medium, design: .rounded))
                    .foregroundStyle(.white.opacity(0.75))
                    .multilineTextAlignment(.center)
            }
            Text("Prayer times: AlAdhan  ·  Weather: Open-Meteo")
                .font(.system(size: 9, weight: .medium, design: .rounded))
                .foregroundStyle(.white.opacity(0.58))
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 1)
    }
}
