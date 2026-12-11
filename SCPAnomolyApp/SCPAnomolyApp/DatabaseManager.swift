import Foundation
import SQLite

final class DatabaseManager {

    static let shared = DatabaseManager()

    let db: Connection
    let locations = Table("locations")
    let locId = Expression<Int64>("id")
    let locName = Expression<String>("name")
    let locTown = Expression<String>("town")
    let locDescription = Expression<String>("description")

    let anomalies = Table("anomalies")
    let anomId = Expression<Int64>("id")
    let anomDesignation = Expression<String>("designation")
    let anomClass = Expression<String>("anomaly_class")
    let anomDescription = Expression<String>("description")
    let anomContainment = Expression<String>("containment_class")
    let anomThreatLevel = Expression<Int>("threat_level")
    let anomLocationId = Expression<Int64>("location_id")

    private init() {

        let path = NSSearchPathForDirectoriesInDomains(
            .documentDirectory, .userDomainMask, true)[0]
        do {
            db = try Connection("\(path)/anomalylog.sqlite")
            db.foreignKeys = true
            try createTables()
            try seedLocationsIfEmpty()
            #if DEBUG
            try printReportQueryPlans()
            #endif
        } catch {
            fatalError("Database setup failed: \(error)")
        }
    }

    private func createTables() throws {

        try db.run(locations.create(ifNotExists: true) { t in
            t.column(locId, primaryKey: .autoincrement)
            t.column(locName)
            t.column(locTown)
            t.column(locDescription)
        })

        try db.run(anomalies.create(ifNotExists: true) { t in
            t.column(anomId, primaryKey: .autoincrement)
            t.column(anomDesignation)
            t.column(anomClass)
            t.column(anomDescription)
            t.column(anomContainment)
            t.column(anomThreatLevel)
            t.column(anomLocationId, references: locations, locId)
        })

        try db.run(anomalies.dropIndex(anomLocationId, ifExists: true))

        try db.run("CREATE INDEX IF NOT EXISTS idx_anomalies_location_threat ON anomalies(location_id, threat_level)")
    }

    private func seedLocationsIfEmpty() throws {
        let existingCount = try db.scalar(locations.count)
        guard existingCount == 0 else { return }

        let seedData: [(String, String, String)] = [
            ("Mystery Shack", "Gravity Falls", "Tourist trap and secret anomaly archive run by Stan Pines."),
            ("Gravity Falls Cemetery", "Gravity Falls", "Unusually high rate of nighttime disturbances."),
            ("Gravity Falls Forest", "Gravity Falls", "Dense woods north of town, site of most field sightings."),
            ("The Bunker", "Gravity Falls", "Underground research facility built by the Society of the Blind Eye."),
            ("Gideon's Tent of Telepathy", "Gravity Falls", "Former psychic-themed venue, now vacant."),
            ("Lake Gravity Falls", "Gravity Falls", "Site of recurring aquatic anomaly reports.")
        ]

        try db.transaction {
            for (name, town, desc) in seedData {
                try db.run(locations.insert(
                    locName <- name,
                    locTown <- town,
                    locDescription <- desc
                ))
            }
        }
    }

    private func printReportQueryPlans() throws {
        let withLocation = "EXPLAIN QUERY PLAN SELECT * FROM anomalies WHERE threat_level >= ? AND threat_level <= ? AND location_id = ?"
        let allLocations = "EXPLAIN QUERY PLAN SELECT * FROM anomalies WHERE threat_level >= ? AND threat_level <= ?"

        print("QUERY PLAN - report with a location selected:")
        for row in try db.prepare(withLocation, 1, 5, 1) {
            print("   ", row[3].map { "\($0)" } ?? "")
        }
        print("QUERY PLAN - report for all locations:")
        for row in try db.prepare(allLocations, 1, 5) {
            print("   ", row[3].map { "\($0)" } ?? "")
        }
    }

    func fetchAllAnomalies() throws -> [Anomaly] {
        try db.prepare(anomalies).map { row in
            Anomaly(
                id: row[anomId],
                designation: row[anomDesignation],
                anomalyClass: row[anomClass],
                description: row[anomDescription],
                containmentClass: row[anomContainment],
                threatLevel: row[anomThreatLevel],
                locationId: row[anomLocationId]
            )
        }
    }

    @discardableResult
    func insertAnomaly(_ a: Anomaly) throws -> Int64 {
        try db.run(anomalies.insert(
            anomDesignation <- a.designation,
            anomClass <- a.anomalyClass,
            anomDescription <- a.description,
            anomContainment <- a.containmentClass,
            anomThreatLevel <- a.threatLevel,
            anomLocationId <- a.locationId
        ))
    }

    func updateAnomaly(_ a: Anomaly) throws {
        let row = anomalies.filter(anomId == a.id)
        try db.run(row.update(
            anomDesignation <- a.designation,
            anomClass <- a.anomalyClass,
            anomDescription <- a.description,
            anomContainment <- a.containmentClass,
            anomThreatLevel <- a.threatLevel,
            anomLocationId <- a.locationId
        ))
    }

    func deleteAnomaly(id: Int64) throws {
        let row = anomalies.filter(anomId == id)
        try db.run(row.delete())
    }

    func fetchAllLocations() throws -> [Location] {
        try db.prepare(locations).map { row in
            Location(
                id: row[locId],
                name: row[locName],
                town: row[locTown],
                locDescription: row[locDescription]
            )
        }
    }

    func fetchReport(locationId: Int64?, minThreat: Int, maxThreat: Int) throws -> ([Anomaly], AnomalyReportStats) {
        var query = anomalies.filter(anomThreatLevel >= minThreat && anomThreatLevel <= maxThreat)
        if let locationId = locationId {
            query = query.filter(anomLocationId == locationId)
        }

        let results = try db.prepare(query).map { row in
            Anomaly(
                id: row[anomId],
                designation: row[anomDesignation],
                anomalyClass: row[anomClass],
                description: row[anomDescription],
                containmentClass: row[anomContainment],
                threatLevel: row[anomThreatLevel],
                locationId: row[anomLocationId]
            )
        }

        let count = results.count
        let avg = count == 0 ? 0.0 : Double(results.map { $0.threatLevel }.reduce(0, +)) / Double(count)

        return (results, AnomalyReportStats(count: count, averageThreatLevel: avg))
    }
}
