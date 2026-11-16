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
                }

                Section {
                    Picker("Background behavior", selection: $sceneMode) {
                        Text("Automatic").tag("Automatic")
                        Text("Next prayer only").tag("Time of day")
                        Text("Weather priority").tag("Weather first")
                    }
                    .tint(Color(red: 0.95, green: 0.72, blue: 0.45))

                    Text("The scene follows the upcoming prayer: Fajr uses dawn, Dhuhr and Asr use day, Maghrib uses sunset, and Isha uses night. Automatic switches to the rainy scene during rain or storms and adds snow or fog effects. Next prayer only ignores weather; Weather priority also uses the cloudy scene. Weather comes from Open-Meteo for Zakho and refreshes with the app.")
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
                    Label("Home Screen: small and medium widgets", systemImage: "square.grid.2x2")
                    Label("Lock Screen: inline, circular, and rectangular", systemImage: "lock.square")
                    Text("Add a widget by touching and holding the Home or Lock Screen, then choose Zakho Prayer. WidgetKit refreshes on its own schedule.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Section("Data and privacy") {
                    Text("Prayer times come from AlAdhan using the selected method and Asr school. Current weather is provided by Open-Meteo. The app uses fixed Zakho coordinates and does not request location access.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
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
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .tint(Color(red: 1.0, green: 0.82, blue: 0.59))
                }
            }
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
