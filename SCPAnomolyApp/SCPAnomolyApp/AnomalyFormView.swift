import SwiftUI

struct AnomalyFormView: SwiftUI.View {
    @Environment(\.dismiss) private var dismiss

    var existingAnomaly: Anomaly?
    var onSave: (Anomaly) -> Void

    @State private var locations: [Location] = []
    @State private var errorMessage: String?

    @State private var designation: String = ""
    @State private var anomalyClass: String = "Euclid"
    @State private var description: String = ""
    @State private var containmentClass: String = ""
    @State private var threatLevel: Double = 3
    @State private var selectedLocationId: Int64?

    let classOptions = ["Safe", "Euclid", "Keter"]

    var body: some SwiftUI.View {
        Form {
            Section("Designation") {
                TextField("e.g. SCP-GF-001", text: $designation)
            }

            Section("Classification") {
                Picker("Class", selection: $anomalyClass) {
                    ForEach(classOptions, id: \.self) { Text($0) }
                }
                VStack(alignment: .leading) {
                    Text("Threat Level: \(Int(threatLevel))")
                    Slider(value: $threatLevel, in: 1...5, step: 1)
                }
            }

            Section("Details") {
                TextField("Description", text: $description, axis: .vertical)
                TextField("Containment procedure", text: $containmentClass, axis: .vertical)
            }

            Section("Location") {
                if locations.isEmpty {
                    Text("Loading locations…")
                        .foregroundStyle(.secondary)
                } else {
                    Picker("Location", selection: $selectedLocationId) {
                        ForEach(locations) { loc in
                            Text(loc.name).tag(loc.id as Int64?)
                        }
                    }
                    .pickerStyle(.menu)
                }
            }
        }
        .navigationTitle(existingAnomaly == nil ? "New Anomaly" : "Edit Anomaly")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") { save() }
                    .disabled(designation.isEmpty || selectedLocationId == nil)
            }
        }
        .onAppear(perform: loadLocationsThenPopulate)
        .alert("Error", isPresented: .constant(errorMessage != nil)) {
            Button("OK") { errorMessage = nil }
        } message: {
            Text(errorMessage ?? "")
        }
    }

    private func loadLocationsThenPopulate() {
        do {
            locations = try DatabaseManager.shared.fetchAllLocations()
            populateIfEditing()
        } catch {
            errorMessage = "Failed to load locations: \(error)"
        }
    }

    private func populateIfEditing() {
        guard let a = existingAnomaly else {
            selectedLocationId = locations.first?.id
            return
        }
        designation = a.designation
        anomalyClass = a.anomalyClass
        description = a.description
        containmentClass = a.containmentClass
        threatLevel = Double(a.threatLevel)
        selectedLocationId = a.locationId
    }

    private func save() {
        guard let locId = selectedLocationId else { return }
        let result = Anomaly(
            id: existingAnomaly?.id ?? 0,
            designation: designation,
            anomalyClass: anomalyClass,
            description: description,
            containmentClass: containmentClass,
            threatLevel: Int(threatLevel),
            locationId: locId
        )
        onSave(result)
        dismiss()
    }
}
