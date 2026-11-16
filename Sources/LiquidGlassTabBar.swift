import SwiftUI
import UIKit
import Theseus

/// Used only before the system's native Liquid Glass tab bar is available.
struct MainTabBar: View {
    @Binding var selection: MainTab
    @AppStorage("app.accentColor") private var accentColorName = AppAccentColor.gold.rawValue

    private var selectedIndex: Binding<Int> {
        Binding(
            get: { MainTab.allCases.firstIndex(of: selection) ?? 0 },
            set: { index in
                guard MainTab.allCases.indices.contains(index) else { return }
                withAnimation(.easeInOut(duration: 0.22)) {
                    selection = MainTab.allCases[index]
                }
            }
        )
    }

    private var items: [TheseusTabBarItem] {
        MainTab.allCases.map { tab in
            TheseusTabBarItem(
                icon: UIImage(systemName: tab.symbol)?.withRenderingMode(.alwaysTemplate),
                selectedIcon: UIImage(systemName: tab.selectedSymbol)?.withRenderingMode(.alwaysTemplate),
                title: tab.title
            )
        }
    }

    var body: some View {
        TheseusTabBarHost(
            items: items,
            selectedIndex: selectedIndex,
            selectedTintColor: UIColor(AppAccentColor.color(named: accentColorName)),
            unselectedTintColor: TheseusTabBar.nativeUnselectedTint
        )
        .frame(height: 66)
        .padding(.horizontal, 18)
        .padding(.bottom, 5)
        .accessibilityIdentifier("theseus-tab-bar")
    }
}

private struct TheseusTabBarHost: UIViewRepresentable {
    let items: [TheseusTabBarItem]
    @Binding var selectedIndex: Int
    let selectedTintColor: UIColor
    let unselectedTintColor: UIColor

    func makeCoordinator() -> Coordinator {
        Coordinator(self)
    }

    func makeUIView(context: Context) -> TheseusTabBar {
        let bar = TheseusTabBar()
        bar.items = items
        bar.selectedIndex = selectedIndex
        bar.selectedTintColor = selectedTintColor
        bar.unselectedTintColor = unselectedTintColor
        bar.glassBlurRadius = 0
        bar.onItemSelected = { index in
            context.coordinator.parent.selectedIndex = index
        }
        return bar
    }

    func updateUIView(_ uiView: TheseusTabBar, context: Context) {
        context.coordinator.parent = self
        if uiView.items.count != items.count {
            uiView.items = items
        }
        uiView.selectedIndex = selectedIndex
        uiView.selectedTintColor = selectedTintColor
        uiView.unselectedTintColor = unselectedTintColor
        if uiView.glassBlurRadius != 0 {
            uiView.glassBlurRadius = 0
        }
    }

    final class Coordinator {
        var parent: TheseusTabBarHost

        init(_ parent: TheseusTabBarHost) {
            self.parent = parent
        }
    }
}
