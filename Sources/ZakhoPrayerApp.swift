import SwiftUI

@main
struct ZakhoPrayerApp: App {
    @StateObject private var viewModel = PrayerViewModel()
    @StateObject private var notificationManager = PrayerNotificationManager.shared

    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(viewModel)
                .environmentObject(notificationManager)
                .environment(\.locale, Locale(identifier: "en"))
                .preferredColorScheme(.dark)
        }
    }
}
