import SwiftUI

struct AnomalyListView: SwiftUI.View {
    @State private var anomalies: [Anomaly] = []
    @State private var locations: [Location] = []
    @State private var showingForm = false
    @State private var editingAnomaly: Anomaly?
    @State private var errorMessage: String?

    var body: some SwiftUI.View {
        NavigationStack {
            List {
                ForEach(anomalies) { anomaly in
                    Button {
                        editingAnomaly = anomaly
                        showingForm = true
                    } label: {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(anomaly.designation).font(.headline)
                            Text("\(anomaly.anomalyClass) · Threat \(anomaly.threatLevel) · \(locationName(for: anomaly.locationId))")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .buttonStyle(.plain)
                }
                .onDelete(perform: delete)
            }
            .navigationTitle("Anomalies")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button {
                        editingAnomaly = nil
                        showingForm = true
                    } label: {
                        Label("Add", systemImage: "plus")
                    }
                }
            }
            .sheet(isPresented: $showingForm) {
                NavigationStack {
                    AnomalyFormView(
                        existingAnomaly: editingAnomaly,
                        onSave: save
                    )
                }
            }
            .onAppear(perform: loadData)
            .alert("Error", isPresented: .constant(errorMessage != nil)) {
                Button("OK") { errorMessage = nil }
            } message: {
                Text(errorMessage ?? "")
            }
        }
    }

    private func locationName(for id: Int64) -> String {
        locations.first(where: { $0.id == id })?.name ?? "Unknown"
    }

    private func loadData() {
        do {
            locations = try DatabaseManager.shared.fetchAllLocations()
            anomalies = try DatabaseManager.shared.fetchAllAnomalies()
        } catch {
            errorMessage = "Failed to load data: \(error)"
        }
    }

    private func save(_ anomaly: Anomaly) {
        do {
            if anomaly.id == 0 {
                try DatabaseManager.shared.insertAnomaly(anomaly)
            } else {
                try DatabaseManager.shared.updateAnomaly(anomaly)
            }
            anomalies = try DatabaseManager.shared.fetchAllAnomalies()
        } catch {
            errorMessage = "Save failed: \(error)"
        }
    }

    private func delete(at offsets: IndexSet) {
        for index in offsets {
            let anomaly = anomalies[index]
            do {
                try DatabaseManager.shared.deleteAnomaly(id: anomaly.id)
            } catch {
                errorMessage = "Delete failed: \(error)"
            }
        }
        do {
            anomalies = try DatabaseManager.shared.fetchAllAnomalies()
        } catch {
            errorMessage = "Reload failed: \(error)"
        }
    }
}
