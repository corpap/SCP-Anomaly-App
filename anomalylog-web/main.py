"""AnomalyLog web version (CS348 project, extra credit: cloud deployment).

Same two tables and the same two features as the iPhone app:
  * Requirement 1: add / edit / delete anomalies
  * Requirement 2: filtered report with count and average threat level

Stack: Python, Flask, PostgreSQL (Cloud SQL on Google Cloud), pg8000 driver.
"""
import os
import threading
from contextlib import contextmanager

import pg8000.dbapi
from flask import Flask, abort, flash, redirect, render_template, request, url_for

app = Flask(__name__)
app.secret_key = os.environ.get("SECRET_KEY", "dev-only-not-secret")

CLASSES = ["Safe", "Euclid", "Keter"]

SEED_LOCATIONS = [
    ("Mystery Shack", "Gravity Falls", "Tourist trap and secret anomaly archive run by Stan Pines."),
    ("Gravity Falls Cemetery", "Gravity Falls", "Unusually high rate of nighttime disturbances."),
    ("Gravity Falls Forest", "Gravity Falls", "Dense woods north of town, site of most field sightings."),
    ("The Bunker", "Gravity Falls", "Underground research facility built by the Society of the Blind Eye."),
    ("Gideon's Tent of Telepathy", "Gravity Falls", "Former psychic-themed venue, now vacant."),
    ("Lake Gravity Falls", "Gravity Falls", "Site of recurring aquatic anomaly reports."),
]

# ---------------------------------------------------------------------------
# Schema. Foreign keys are always enforced in PostgreSQL.
# ---------------------------------------------------------------------------
SCHEMA = [
    """CREATE TABLE IF NOT EXISTS locations (
           id          SERIAL PRIMARY KEY,
           name        TEXT NOT NULL UNIQUE,
           town        TEXT NOT NULL,
           description TEXT NOT NULL
       )""",
    """CREATE TABLE IF NOT EXISTS anomalies (
           id                SERIAL PRIMARY KEY,
           designation       TEXT NOT NULL,
           anomaly_class     TEXT NOT NULL CHECK (anomaly_class IN ('Safe', 'Euclid', 'Keter')),
           description       TEXT NOT NULL DEFAULT '',
           containment_class TEXT NOT NULL DEFAULT '',
           threat_level      INTEGER NOT NULL CHECK (threat_level BETWEEN 1 AND 5),
           location_id       INTEGER NOT NULL REFERENCES locations (id)
       )""",
    # Composite index: serves the report when a location is chosen
    #   WHERE location_id = ? AND threat_level BETWEEN ? AND ?
    "CREATE INDEX IF NOT EXISTS idx_anomalies_location_threat ON anomalies (location_id, threat_level)",
]


# ---------------------------------------------------------------------------
# Database connection
# On Google Cloud the INSTANCE_CONNECTION_NAME variable is set (app.yaml) and we
# connect through the Cloud SQL Python Connector. Locally we connect directly.
# ---------------------------------------------------------------------------
_connector = None
_connector_lock = threading.Lock()


def _cloud_sql_connect():
    global _connector
    from google.cloud.sql.connector import Connector

    with _connector_lock:
        if _connector is None:
            _connector = Connector(refresh_strategy="lazy")
    return _connector.connect(
        os.environ["INSTANCE_CONNECTION_NAME"],
        "pg8000",
        user=os.environ["DB_USER"],
        password=os.environ["DB_PASS"],
        db=os.environ["DB_NAME"],
    )


def _local_connect():
    kwargs = dict(
        user=os.environ.get("DB_USER", "postgres"),
        password=os.environ.get("DB_PASS") or None,
        database=os.environ.get("DB_NAME", "anomalylog"),
    )
    sock = os.environ.get("DB_SOCKET")
    if sock:
        return pg8000.dbapi.connect(unix_sock=sock, **kwargs)
    return pg8000.dbapi.connect(
        host=os.environ.get("DB_HOST", "localhost"),
        port=int(os.environ.get("DB_PORT", "5432")),
        **kwargs,
    )


@contextmanager
def db():
    """One database transaction per block: commit if it succeeds, roll back if
    anything raises, always close the connection."""
    conn = _cloud_sql_connect() if os.environ.get("INSTANCE_CONNECTION_NAME") else _local_connect()
    try:
        yield conn
        conn.commit()
    except Exception:
        conn.rollback()
        raise
    finally:
        conn.close()


_schema_ready = False


def ensure_schema():
    """Create the tables and seed the six locations, all in ONE transaction.
    The advisory lock makes two app instances starting at the same moment take
    turns instead of colliding."""
    global _schema_ready
    if _schema_ready:
        return
    with db() as conn:
        cur = conn.cursor()
        cur.execute("SELECT pg_advisory_xact_lock(348001)")
        for statement in SCHEMA:
            cur.execute(statement)
        for name, town, desc in SEED_LOCATIONS:
            cur.execute(
                "INSERT INTO locations (name, town, description) VALUES (%s, %s, %s) "
                "ON CONFLICT (name) DO NOTHING",
                (name, town, desc),
            )
    _schema_ready = True


@app.before_request
def _make_sure_schema_exists():
    ensure_schema()


# ---------------------------------------------------------------------------
# Helpers
# ---------------------------------------------------------------------------
def fetch_locations(cur):
    """Feeds every location drop-down in the UI straight from the database
    (nothing is hardcoded in the HTML)."""
    cur.execute("SELECT id, name FROM locations ORDER BY name")
    return cur.fetchall()


def read_anomaly_form(form):
    values = {
        "designation": form.get("designation", "").strip(),
        "anomaly_class": form.get("anomaly_class", ""),
        "description": form.get("description", "").strip(),
        "containment_class": form.get("containment_class", "").strip(),
        "threat_level": form.get("threat_level", ""),
        "location_id": form.get("location_id", ""),
    }
    errors = []
    if not values["designation"]:
        errors.append("Designation is required.")
    elif len(values["designation"]) > 100:
        errors.append("Designation must be 100 characters or fewer.")
    if values["anomaly_class"] not in CLASSES:
        errors.append("Pick a class.")
    try:
        threat = int(values["threat_level"])
        if not 1 <= threat <= 5:
            raise ValueError
    except ValueError:
        errors.append("Threat level must be a whole number from 1 to 5.")
        threat = None
    try:
        location_id = int(values["location_id"])
    except ValueError:
        errors.append("Pick a location.")
        location_id = None
    return values, errors, threat, location_id


def render_form(values, title, action, error_messages=()):
    with db() as conn:
        locations = fetch_locations(conn.cursor())
    for message in error_messages:
        flash(message, "error")
    return render_template(
        "form.html", values=values, title=title, action=action, classes=CLASSES, locations=locations
    )


# ---------------------------------------------------------------------------
# Requirement 1: add / edit / delete anomalies
# ---------------------------------------------------------------------------
@app.route("/")
def index():
    with db() as conn:
        cur = conn.cursor()
        cur.execute(
            "SELECT a.id, a.designation, a.anomaly_class, a.threat_level, l.name "
            "FROM anomalies a JOIN locations l ON l.id = a.location_id "
            "ORDER BY a.id"
        )
        rows = cur.fetchall()
    return render_template("anomalies.html", rows=rows)


@app.route("/anomalies/new", methods=["GET", "POST"])
def new_anomaly():
    action = url_for("new_anomaly")
    if request.method == "GET":
        defaults = {"designation": "", "anomaly_class": "Euclid", "description": "",
                    "containment_class": "", "threat_level": "3", "location_id": ""}
        return render_form(defaults, "New anomaly", action)

    values, errors, threat, location_id = read_anomaly_form(request.form)
    if errors:
        return render_form(values, "New anomaly", action, errors)
    try:
        with db() as conn:
            conn.cursor().execute(
                "INSERT INTO anomalies "
                "(designation, anomaly_class, description, containment_class, threat_level, location_id) "
                "VALUES (%s, %s, %s, %s, %s, %s)",
                (values["designation"], values["anomaly_class"], values["description"],
                 values["containment_class"], threat, location_id),
            )
    except pg8000.dbapi.DatabaseError:
        return render_form(values, "New anomaly", action, ["Could not save: that location does not exist."])
    flash("Anomaly added.", "ok")
    return redirect(url_for("index"))


@app.route("/anomalies/<int:anomaly_id>/edit", methods=["GET", "POST"])
def edit_anomaly(anomaly_id):
    action = url_for("edit_anomaly", anomaly_id=anomaly_id)
    if request.method == "GET":
        with db() as conn:
            cur = conn.cursor()
            cur.execute(
                "SELECT designation, anomaly_class, description, containment_class, threat_level, location_id "
                "FROM anomalies WHERE id = %s",
                (anomaly_id,),
            )
            row = cur.fetchone()
        if row is None:
            abort(404)
        values = dict(zip(
            ["designation", "anomaly_class", "description", "containment_class", "threat_level", "location_id"],
            [str(v) if isinstance(v, int) else v for v in row],
        ))
        return render_form(values, "Edit anomaly", action)

    values, errors, threat, location_id = read_anomaly_form(request.form)
    if errors:
        return render_form(values, "Edit anomaly", action, errors)
    try:
        with db() as conn:
            cur = conn.cursor()
            cur.execute(
                "UPDATE anomalies SET designation = %s, anomaly_class = %s, description = %s, "
                "containment_class = %s, threat_level = %s, location_id = %s WHERE id = %s",
                (values["designation"], values["anomaly_class"], values["description"],
                 values["containment_class"], threat, location_id, anomaly_id),
            )
            if cur.rowcount == 0:
                abort(404)
    except pg8000.dbapi.DatabaseError:
        return render_form(values, "Edit anomaly", action, ["Could not save: that location does not exist."])
    flash("Anomaly updated.", "ok")
    return redirect(url_for("index"))


@app.route("/anomalies/<int:anomaly_id>/delete", methods=["POST"])
def delete_anomaly(anomaly_id):
    with db() as conn:
        conn.cursor().execute("DELETE FROM anomalies WHERE id = %s", (anomaly_id,))
    flash("Anomaly deleted.", "ok")
    return redirect(url_for("index"))


# ---------------------------------------------------------------------------
# Requirement 2: filtered report with statistics
# ---------------------------------------------------------------------------
def _int_arg(name, default):
    try:
        return max(1, min(5, int(request.args.get(name, default))))
    except ValueError:
        return default


@app.route("/report")
def report():
    min_threat = _int_arg("min_threat", 1)
    max_threat = _int_arg("max_threat", 5)
    if min_threat > max_threat:
        min_threat, max_threat = max_threat, min_threat
    location_arg = request.args.get("location", "")

    # The WHERE text is built only from fixed fragments written here; every
    # value the user controls travels separately as a bound parameter (%s).
    where = "a.threat_level BETWEEN %s AND %s"
    params = [min_threat, max_threat]
    if location_arg.isdigit():
        where += " AND a.location_id = %s"
        params.append(int(location_arg))

    with db() as conn:
        cur = conn.cursor()
        locations = fetch_locations(cur)
        cur.execute(
            "SELECT a.id, a.designation, a.anomaly_class, a.threat_level, l.name, "
            "a.description, a.containment_class "
            "FROM anomalies a JOIN locations l ON l.id = a.location_id "
            "WHERE " + where + " ORDER BY a.threat_level DESC, a.id",
            params,
        )
        rows = cur.fetchall()
        cur.execute("SELECT COUNT(*), AVG(a.threat_level) FROM anomalies a WHERE " + where, params)
        count, average = cur.fetchone()

    return render_template(
        "report.html",
        rows=rows,
        locations=locations,
        count=count,
        average=float(average) if average is not None else 0.0,
        selected_location=location_arg,
        min_threat=min_threat,
        max_threat=max_threat,
    )


if __name__ == "__main__":
    app.run(host="127.0.0.1", port=int(os.environ.get("PORT", "8080")), debug=False)
