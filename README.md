# AnomalyLog (CS348 Semester Project)

An SCP-style anomaly catalog for Gravity Falls, Oregon. Users catalog anomalies, tie each one to a location, and run filtered reports.

**Stack:** Swift, SwiftUI, SQLite.swift (local SQLite database), built in Xcode for the iOS Simulator.

## Database design

**Locations** (supporting table)
- `id` INTEGER, primary key
- `name`, `town`, `description` TEXT

**Anomalies** (main table)
- `id` INTEGER, primary key
- `designation`, `anomaly_class`, `description`, `containment_class` TEXT
- `threat_level` INTEGER (1 to 5)
- `location_id` INTEGER, foreign key to `Locations(id)`

One location has many anomalies; each anomaly belongs to one location.

## Features

- **Requirement 1 (Anomalies tab):** add, edit and delete anomalies. The location drop-down is built from a live query of the `locations` table.
- **Requirement 2 (Report tab):** filter by location and a threat-level range. Shows the matching anomalies plus the count and average threat level. Location choices also come from the database.

## How to run

1. Open the project in Xcode.
2. Dependency: SQLite.swift, added through Swift Package Manager (File > Add Package Dependencies).
3. Choose an iPhone simulator and press Run. The database file is created automatically on first launch and the six Gravity Falls locations are seeded.

## SQL injection protection

All database access is in `DatabaseManager.swift` and uses SQLite.swift's typed query builder (`Table`, `Expression`, `.filter`, `.insert`, `.update`). Values entered by the user are passed to SQLite as bound parameters, not joined into a SQL string, so text typed into a field is always treated as data and never as SQL. The only raw SQL strings in the code are constants with no user input (the `CREATE INDEX` statement and the `EXPLAIN QUERY PLAN` helper, which uses `?` placeholders).

**How to check it:** add an anomaly whose designation is `'); DROP TABLE anomalies;--`. It is saved as ordinary text, shown in the list, and the table is unaffected.

Foreign keys are switched on for the connection (`db.foreignKeys = true`). SQLite ignores foreign key constraints unless this is enabled, so without it an anomaly could be saved with a location that does not exist.

## Indexes

- **`idx_anomalies_location_threat` on `Anomalies(location_id, threat_level)`.** Used by the Report tab when a location is selected: `WHERE location_id = ? AND threat_level >= ? AND threat_level <= ?`. The database goes straight to that location's rows and then to the threat range inside them. Because `location_id` is the first column, it also serves lookups by location alone.
- **No index for the "All locations" report.** `threat_level` has only five possible values, so most rows match any range and an index would barely narrow the search. SQLite reads the table, which is the cheapest option here.
- **`Locations`.** The drop-down query reads all six rows, so a scan is the cheapest plan. Lookups by `id` need no extra index, because an `INTEGER PRIMARY KEY` is the row id that the table itself is organized by.

The debug build prints SQLite's query plan for both report cases to the Xcode console on launch. `SEARCH ... USING INDEX` means the index is used; `SCAN` means every row is read.

## Transactions and isolation

- Each single INSERT, UPDATE or DELETE is atomic by itself in SQLite.
- The one multi-statement write is seeding the six locations. It runs inside `db.transaction { ... }`, so either all six are saved or none are. Before this change, an interruption halfway could leave a partly filled table that the `count == 0` check would never fix.
- **Isolation:** SQLite transactions are serializable. Writes are serialized, so one connection never sees another's half-finished changes. This app has one user and one connection, so there is no isolation level to tune.
- **Multi-user discussion:** if many people used one shared database, two people editing the same anomaly could overwrite each other (a lost update). A server database such as PostgreSQL would be used, with a version column to detect conflicting edits, or a stricter isolation level for the edit step.

## Changes since Stage 2

- Fixed the Add Anomaly screen: it now loads the location list itself, which fixed an empty, unclickable Location row.
- Replaced the single-column index on `location_id` with a composite index on `(location_id, threat_level)`.
- Turned on foreign key enforcement.
- Wrapped location seeding in a transaction.

## Cloud version (extra credit)

LINK - https://anomalylog.uc.r.appspot.com

A native iPhone app cannot have a web address, so the same two tables and two features were also built as a small web app in the `anomalylog-web/` folder and deployed to Google Cloud.

- **Stack:** Python, Flask, PostgreSQL (Cloud SQL), hosted on App Engine. Deployment steps are in `anomalylog-web/DEPLOY.md`.
- **Live URL:** (paste your address here)
- **Same design:** `locations` and `anomalies` tables, the same composite index, and a foreign key (PostgreSQL always enforces it).
- **SQL injection:** every value goes to the database as a bound parameter (`%s` placeholders with the pg8000 driver). The few SQL fragments built in code are fixed text with no user input, and HTML pages escape all displayed text.
- **Transactions:** each web request runs in one transaction that commits on success and rolls back on any error. Creating the tables and seeding the locations is one transaction guarded by an advisory lock, so two app instances starting together cannot collide. PostgreSQL's default isolation level is READ COMMITTED.
- **Security:** the database has no authorized networks; the app reaches it only through Google's authenticated Cloud SQL connector. The database password lives only in `app.yaml`, which is not committed (see `.gitignore`).
- **Known gaps:** no user login and no CSRF protection, which is acceptable for a class project.

## AI Usage

I used Claude and the built in copilot within vscode for help with things such as syntax, figuring out what errors mean, debugging, code cleanup/improvement, and overall issue detection using the handouts. I also used it a lot whilst setting up the web version of the app for extra credit because there were quite a few command line issues which I was not sure how to handle. Everything that ai wrote is understood and verified by me.
