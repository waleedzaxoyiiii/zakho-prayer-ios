import Foundation
import SwiftUI
import WidgetKit

struct SettingsView: View {
    @EnvironmentObject private var viewModel: PrayerViewModel
    @Environment(\.dismiss) private var dismiss

    @AppStorage("prayer.method") private var calculationMethod = 3
    @AppStorage("prayer.school") private var asrSchool = 0
    @AppStorage("prayer.24Hour") private var uses24HourClock = true
    @AppStorage("scene.mode") private var sceneMode = "Automatic"
    @AppStorage("prayer.offset.Fajr") private var fajrOffset = 0
    @AppStorage("prayer.offset.Dhuhr") private var dhuhrOffset = 0
    @AppStorage("prayer.offset.Asr") private var asrOffset = 0
    @AppStorage("prayer.offset.Maghrib") private var maghribOffset = 0
    @AppStorage("prayer.offset.Isha") private var ishaOffset = 0

    @State private var isApplying = false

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
                    Picker("Background behavior", selection: $sceneMode) {
                        Text("Automatic").tag("Automatic")
                        Text("Next prayer only").tag("Time of day")
                        Text("Weather priority").tag("Weather first")
                    }
                    .tint(Color(red: 0.95, green: 0.72, blue: 0.45))

                    Text("The scene follows the upcoming prayer: Fajr uses dawn, Dhuhr and Asr use daytime, Maghrib uses a warm sunset treatment, and Isha uses night. Automatic switches to the rainy scene during rain or storms, adds snow or fog effects, and softens the scene under clouds. Next prayer only ignores weather; Weather priority emphasizes cloud cover. Weather comes from Open-Meteo for Zakho and refreshes with the app.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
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
                    Text("Open the app once to load live data. Add Zakho Prayer or Zakho Weather by touching and holding the Home or Lock Screen. WidgetKit refreshes on its own schedule and keeps the last saved weather when offline.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("Data and privacy") {
                    Text("Prayer times are calculated by AlAdhan for Zakho coordinates. The default is Muslim World League; Asr follows the selected school and personal adjustments. The Kurdistan Region Ministry's public services page does not list a Zakho prayer timetable, so these calculated times are not presented as an official local schedule. Confirm any local adjustment with your mosque. Weather forecasts are provided by Open-Meteo. App and widgets share the cached weather through App Group group.com.waleedzaxoy.zakhoprayer; enable it in the signing profile. The app uses fixed Zakho coordinates and does not request location access.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                    Link("AlAdhan prayer-times API", destination: URL(string: "https://aladhan.com/prayer-times-api")!)
                        .font(.footnote)
                    Link("AlAdhan calculation methods", destination: URL(string: "https://aladhan.com/calculation-methods")!)
                        .font(.footnote)
                    Link("Open-Meteo forecast API and weather codes", destination: URL(string: "https://open-meteo.com/en/docs")!)
                        .font(.footnote)
                    Link("Kurdistan Region Ministry services", destination: URL(string: "https://gov.krd/english/government/entities/moera/services/")!)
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
