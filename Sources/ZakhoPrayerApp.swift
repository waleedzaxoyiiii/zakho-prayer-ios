import SwiftUI

@main
struct ZakhoPrayerApp: App {
    @StateObject private var viewModel = PrayerViewModel()

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(viewModel)
                .environment(\.locale, Locale(identifier: "en"))
                .preferredColorScheme(.dark)
        }
    }
}
