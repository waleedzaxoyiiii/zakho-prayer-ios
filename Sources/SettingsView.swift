import Foundation
import SwiftUI
import WidgetKit

struct SettingsView: View {
    @EnvironmentObject private var viewModel: PrayerViewModel
    @Environment(\.dismiss) private var dismiss

    @AppStorage("prayer.method") private var calculationMethod = 3
    @AppStorage("prayer.school") private var asrSchool = 0
    @AppStorage("prayer.24Hour") private var uses24HourClock = true
    @AppStorage("scene.animation") private var sceneAnimationEnabled = true
    @AppStorage("prayer.offset.Fajr") private var fajrOffset = 0
    @AppStorage("prayer.offset.Dhuhr") private var dhuhrOffset = 0
    @AppStorage("prayer.offset.Asr") private var asrOffset = 0
    @AppStorage("prayer.offset.Maghrib") private var maghribOffset = 0
    @AppStorage("prayer.offset.Isha") private var ishaOffset = 0

    @State private var isApplying = false
    @State private var isShowingWeatherDetails = false

    var body: some View {
        NavigationStack {
            Form {
                Section("Prayer calculations") {
                    Picker("Calculation method", selection: $calculationMethod) {
                        Text("Muslim World League").tag(3)
                        Text("Egyptian General Authority").tag(5)
                        Text("Umm Al-Qura, Makkah").tag(4)
                        Text("University of Islamic Sciences, Karachi").tag(1)
                        Text("ISNA").tag(2)
                    }
                    .tint(Color(red: 0.95, green: 0.72, blue: 0.45))

                    Picker("Asr calculation", selection: $asrSchool) {
                        Text("Shafi'i").tag(0)
                        Text("Hanafi").tag(1)
                    }
                    .tint(Color(red: 0.95, green: 0.72, blue: 0.45))

                    Toggle("Use 24-hour clock", isOn: $uses24HourClock)
                        .tint(Color(red: 0.82, green: 0.62, blue: 0.39))
                        .onChange(of: uses24HourClock) { value in
                            viewModel.setClockFormat(value)
                        }
                }

                Section {
                    Toggle("Animate bridge and weather layers", isOn: $sceneAnimationEnabled)
                        .tint(Color(red: 0.82, green: 0.62, blue: 0.39))
                    Text("The Dalal Bridge scene follows Zakho's current local time and the current weather returned by Open-Meteo—not the next prayer. Clear skies can show the sun, clouds drift only when reported, and rain or lightning appears only for matching current conditions. iOS Reduce Motion is respected.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Button {
                        isShowingWeatherDetails = true
                    } label: {
                        Label("Weather source and accuracy", systemImage: "info.circle")
                    }
                } header: {
                    Text("Appearance")
                }

                Section {
                    DisclosureGroup("Adjust prayer times") {
                        offsetStepper("Fajr", value: $fajrOffset)
                        offsetStepper("Dhuhr", value: $dhuhrOffset)
                        offsetStepper("Asr", value: $asrOffset)
                        offsetStepper("Maghrib", value: $maghribOffset)
                        offsetStepper("Isha", value: $ishaOffset)

                        Button("Reset all adjustments") {
                            fajrOffset = 0
                            dhuhrOffset = 0
                            asrOffset = 0
                            maghribOffset = 0
                            ishaOffset = 0
                        }
                        .font(.footnote.weight(.semibold))
                        .tint(.orange)
                        .padding(.top, 4)
                    }
                    Text("Offsets are applied to the displayed times and countdown. Confirm your calculation method and local timetable before relying on reminders.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                } header: {
                    Text("Fine tuning")
                }

                Section("Widgets") {
                    Label("Prayer and weather: small, medium, and large", systemImage: "square.grid.2x2")
                    Label("Weather widget includes an hourly forecast", systemImage: "cloud.sun.fill")
                    Label("Lock Screen: inline, circular, and rectangular", systemImage: "lock.square")
                    Text("Open the app once to load data. Add Zakho Prayer or Zakho Weather by touching and holding the Home or Lock Screen. iOS schedules widget refreshes and can defer them; widgets keep the last successful weather reading and its original time if offline.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("Data and privacy") {
                    Text("Prayer times are calculated by AlAdhan for Zakho (37.1445, 42.6856) using the selected method and Asr school; they are not presented as an official local timetable. Weather is an Open-Meteo model-based Local Weather Estimate for Zakho (37.14871, 42.68591), not a direct station reading. Both use Asia/Baghdad time (UTC+3), labelled as Zakho local time in the app. The app and widgets share weather through App Group group.com.waleedzaxoy.zakhoprayer; the signing profile must enable this group. A live Qibla compass is optional: only when you press Enable live compass does iOS ask for while-using location to calibrate true north. The app does not store or upload that location.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Link("AlAdhan prayer-times API", destination: URL(string: "https://aladhan.com/prayer-times-api")!)
                        .font(.footnote)
                    Link("AlAdhan calculation methods", destination: URL(string: "https://aladhan.com/calculation-methods")!)
                        .font(.footnote)
                    Link("Open-Meteo Forecast API and weather codes", destination: URL(string: "https://open-meteo.com/en/docs")!)
                        .font(.footnote)
                    Link("Kurdistan Region meteorology authority", destination: URL(string: "https://gov.krd/motac-en/contact/")!)
                        .font(.footnote)
                    Link("Iraq agrometeorological station list", destination: URL(string: "https://www.agromet.gov.iq/eng/station_list.php")!)
                        .font(.footnote)
                    Link("Zakho WMO station archive (40605)", destination: URL(string: "https://meteomanz.com/sy1?l=1&ind=40605")!)
                        .font(.footnote)
                    Link("METAR observation API documentation", destination: URL(string: "https://aviationweather.gov/data/api/")!)
                        .font(.footnote)
                    Link("Dalal Bridge image credit", destination: URL(string: "https://commons.wikimedia.org/wiki/File:Delal_Bridge_in_Zakho_(201).jpg")!)
                        .font(.footnote)
                }

                Section {
                    Button {
                        Task {
                            isApplying = true
                            await viewModel.refresh()
                            WidgetCenter.shared.reloadAllTimelines()
                            isApplying = false
                            dismiss()
                        }
                    } label: {
                        HStack {
                            Spacer()
                            if isApplying {
                                ProgressView().tint(.white)
                            } else {
                                Text("Apply settings and refresh")
                                    .fontWeight(.semibold)
                            }
                            Spacer()
                        }
                    }
                    .disabled(isApplying)
                    .listRowBackground(Color(red: 0.55, green: 0.36, blue: 0.23))
                }
            }
            .scrollContentBackground(.hidden)
            .background(Color(red: 0.035, green: 0.06, blue: 0.10))
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbarBackground(.visible, for: .navigationBar)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .tint(Color(red: 1.0, green: 0.82, blue: 0.59))
                }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(Color(red: 0.035, green: 0.06, blue: 0.10).ignoresSafeArea())
        .sheet(isPresented: $isShowingWeatherDetails) {
            WeatherSourceDetails(weather: viewModel.weather)
        }
    }

    private func offsetStepper(_ title: String, value: Binding<Int>) -> some View {
        Stepper(value: value, in: -30...30, step: 1) {
            HStack {
                Text(title)
                Spacer()
                Text(value.wrappedValue == 0 ? "No adjustment" : String(format: "%+d min", value.wrappedValue))
                    .font(.footnote.monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
    }
}
