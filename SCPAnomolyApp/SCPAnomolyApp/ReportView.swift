import SwiftUI

struct ReportView: SwiftUI.View {
    @State private var locations: [Location] = []
    @State private var selectedLocationId: Int64? = nil
    @State private var minThreat: Double = 1
    @State private var maxThreat: Double = 5

    @State private var results: [Anomaly] = []
    @State private var stats = AnomalyReportStats(count: 0, averageThreatLevel: 0)
    @State private var errorMessage: String?

    var body: some SwiftUI.View {
        NavigationStack {
            Form {
                Section("Filters") {
                    Picker("Location", selection: $selectedLocationId) {
                        Text("All locations").tag(Int64?.none)
                        ForEach(locations) { loc in
                            Text(loc.name).tag(loc.id as Int64?)
                        }
                    }

                    VStack(alignment: .leading) {
                        Text("Threat level: \(Int(minThreat)) to \(Int(maxThreat))")
                        HStack {
                            Text("Min")
                            Slider(value: $minThreat, in: 1...5, step: 1)
                        }
                        HStack {
                            Text("Max")
                            Slider(value: $maxThreat, in: 1...5, step: 1)
                        }
                    }

                    Button("Run Report") { runReport() }
                }

                Section("Stats") {
                    Text("Matching anomalies: \(stats.count)")
                    Text("Average threat level: \(String(format: "%.2f", stats.averageThreatLevel))")
                }

                Section("Results") {
                    if results.isEmpty {
                        Text("No anomalies match these filters.")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(results) { anomaly in
                            VStack(alignment: .leading) {
                                Text(anomaly.designation).font(.headline)
                                Text("\(anomaly.anomalyClass) · Threat \(anomaly.threatLevel)")
                                    .font(.subheadline)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Report")
            .onAppear(perform: initialLoad)
            .alert("Error", isPresented: .constant(errorMessage != nil)) {
                Button("OK") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func initialLoad() {
        do {
            locations = try DatabaseManager.shared.fetchAllLocations()
            runReport()
        } catch {
            errorMessage = "Failed to load locations: \(error)"
        }
    }

    private func runReport() {
        do {
            let (fetched, computedStats) = try DatabaseManager.shared.fetchReport(
                locationId: selectedLocationId,
                minThreat: Int(minThreat),
                maxThreat: Int(maxThreat)
            )
            results = fetched
            stats = computedStats
        } catch {
            errorMessage = "Report query failed: \(error)"
        }
    }
}
