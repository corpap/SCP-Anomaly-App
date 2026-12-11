import SwiftUI

struct ContentView: SwiftUI.View {
    var body: some SwiftUI.View {
        TabView {
            AnomalyListView()
                .tabItem { Label("Anomalies", systemImage: "list.bullet") }

            ReportView()
                .tabItem { Label("Report", systemImage: "chart.bar") }
        }
    }
}
