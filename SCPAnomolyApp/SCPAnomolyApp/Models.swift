import Foundation

struct Anomaly: Identifiable {
    var id: Int64
    var designation: String       // e.g. "SCP-GF-003"
    var anomalyClass: String      // e.g. "Euclid", "Keter", "Safe"
    var description: String
    var containmentClass: String  // short containment summary
    var threatLevel: Int          // 1 (low) to 5 (critical)
    var locationId: Int64
}

struct Location: Identifiable, Hashable {
    var id: Int64
    var name: String
    var town: String
    var locDescription: String
}

// Simple struct for the aggregate stats shown on the report screen.
struct AnomalyReportStats {
    var count: Int
    var averageThreatLevel: Double
}
