# GPU Cluster Hub

A PostgreSQL database and Java desktop application for a shared graduate-student GPU cluster: a
catalog of AI models and their checkpoints, the hardware inventory, GPU reservations with conflict
detection and weekly group quotas, jobs, reports, and a slot finder. UC Riverside CS 166 project.

- Final report: [`docs/final_report.md`](docs/final_report.md)
- Test cases and results: [`docs/testing_checklist.md`](docs/testing_checklist.md)

## Setup on a fresh Mac

These steps take about 15 minutes. They work on Apple-silicon and Intel Macs with macOS 13 or newer.
Run every command in **Terminal**.

### 1. Install the tools

Install Apple's command line tools, which include `git` and `python3` (skip if `git --version` already works):

```bash
xcode-select --install
```

Install [Homebrew](https://brew.sh) (skip if `brew --version` already works). At the end, the installer
prints two or three "Next steps" commands that add `brew` to your PATH. Run them.

```bash
/bin/bash -c "$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)"
```

Install PostgreSQL 16, Java 17 and Maven:

```bash
brew install postgresql@16 openjdk@17 maven
```

Homebrew does not put PostgreSQL 16 and Java 17 on the PATH by itself. Add them to your shell
settings, then open a new Terminal window:

```bash
cat >> ~/.zshrc <<'EOF'
export PATH="$(brew --prefix postgresql@16)/bin:$PATH"
export JAVA_HOME="$(brew --prefix openjdk@17)/libexec/openjdk.jdk/Contents/Home"
export PATH="$JAVA_HOME/bin:$PATH"
EOF
```

Check them in the **new** window:

```bash
psql --version     # psql (PostgreSQL) 16.x
java -version      # openjdk version "17.x"
mvn -version       # Apache Maven 3.x ... Java version: 17.x
```

### 2. Start PostgreSQL

```bash
brew services start postgresql@16     # also starts it again after every reboot
pg_isready                            # "accepting connections"
```

Homebrew's PostgreSQL creates a database user with your macOS user name (`whoami` prints it) and no
password.

### 3. Get the code

```bash
git clone https://github.com/PatrickW0914/GPU-Cluster-Hub.git
cd GPU-Cluster-Hub
```

Run every remaining command from this folder, except where it says `cd java`.

### 4. Create and load the database

```bash
createdb gpuhub
psql -d gpuhub -f sql/01_schema.sql           # creates schema gpuhub: 15 tables, triggers, views, indexes
psql -d gpuhub -f data/load_data.sql          # sample data; must show COMMIT (then ANALYZE) and no ERROR
psql -d gpuhub -f tests/constraint_tests.sql  # optional check: ends with 46 passed, 0 failed
```

To reset the data later, run the second and third commands again.

### 5. Tell the app how to connect

```bash
cp java/config/db.properties.example java/config/db.properties
```

Open `java/config/db.properties` in a text editor and set:

```properties
db.url=jdbc:postgresql://localhost:5432/gpuhub?currentSchema=gpuhub
# your macOS user name, as printed by whoami
db.user=YOUR_MAC_USER_NAME
# empty for Homebrew's PostgreSQL
db.password=
```

In this file a `#` only starts a comment at the beginning of a line, so don't put comments after a value.

This file is in `.gitignore`, so your settings are never committed. Instead of the file you can set the
environment variables `GPUHUB_DB_URL`, `GPUHUB_DB_USER` and `GPUHUB_DB_PASSWORD`; they take precedence.

### 6. Build and run

```bash
cd java
mvn -q package                 # builds target/gpuhub.jar (the first build downloads Maven plugins)
java -jar target/gpuhub.jar
```

The window opens with the status bar showing a green **"● Connected to gpuhub as …"** and
**"Current time: 2026-11-02 09:00 (demo snapshot)"**. The sample data is a snapshot taken at that time,
so the app uses it as "now". Tick **Use real time** to switch to the real clock.

To try a booking, follow [`docs/booking_demo.md`](docs/booking_demo.md).

### 7. Run the tests (optional)

From `java/`, after `mvn -q package`:

```bash
java -cp target/gpuhub.jar edu.ucr.cs166.gpuhub.SmokeTest                                # Connected. ai_model rows: 28
java -cp target/gpuhub.jar:target/test-classes edu.ucr.cs166.gpuhub.DaoTestMain       # 70 passed, 0 failed
java -cp target/gpuhub.jar:target/test-classes edu.ucr.cs166.gpuhub.BookingTestMain   # 27 passed, 0 failed
java -cp target/gpuhub.jar:target/test-classes edu.ucr.cs166.gpuhub.ErrorTestMain     # 30 passed, 0 failed
```

The tests clean up after themselves, so the data is unchanged afterwards.

## Troubleshooting

| What you see | What to do |
|---|---|
| `command not found: psql` or `java -version` shows a version other than 17 | Step 1: add the PATH lines and open a **new** Terminal window. |
| `psql: error: connection to server … failed` | PostgreSQL isn't running: `brew services start postgresql@16`. |
| `createdb: error: database "gpuhub" already exists` | Fine: skip `createdb` and continue with the next line. |
| App: "Can't reach the database … Missing database setting db.url" | Step 5: `java/config/db.properties` is missing. |
| App: "Can't reach the database …" with "Connection … refused" | PostgreSQL isn't running, or `db.url` has the wrong port. The app reconnects by itself once it's up. |
| App: "The database refused the login" | `db.user` must be your macOS user name (`whoami`). |
| App: "That database doesn't exist" | Step 4 (`createdb gpuhub`), or check the name in `db.url`. |
| App: "The GPU Cluster Hub tables are missing" | Step 4: load `sql/01_schema.sql` and `data/load_data.sql` into the database in `db.url`. |
| `mvn` fails with "release version 17 not supported" | `JAVA_HOME` doesn't point to Java 17; see step 1. |

## Large dataset and index experiments (optional)

About 96,000 reservations and 259,000 jobs; loading takes about 3 minutes:

```bash
python3 data/generate_data.py --scale large      # writes data_large/ (not in git)
createdb gpuhub_large
psql -d gpuhub_large -f sql/01_schema.sql
psql -d gpuhub_large -f data_large/load_data.sql
psql -X -d gpuhub_large -f sql/04_index_experiments.sql   # about 4 minutes; changes nothing
```

To run the app on it, start it with
`GPUHUB_DB_URL="jdbc:postgresql://localhost:5432/gpuhub_large?currentSchema=gpuhub" java -jar target/gpuhub.jar`.
Results: [`docs/indexing_results.md`](docs/indexing_results.md).

## Repository layout

| Path | Contents |
|---|---|
| `sql/01_schema.sql` | Database creation script: schema `gpuhub`, 15 tables, constraints, triggers, views, indexes |
| `sql/queries/Q1.sql` … `Q8.sql`, `slot_finder.sql` | The app's report queries; each also runs in psql (`psql -d gpuhub -f sql/queries/Q1.sql`) |
| `sql/03_planned_queries.sql` | Phase 1 version of Q1–Q8 |
| `sql/04_index_experiments.sql` | Index experiments for `gpuhub_large` |
| `data/generate_data.py`, `data/*.csv`, `data/load_data.sql` | Sample data generator, small dataset and loader |
| `tests/constraint_tests.sql`, `tests/test_output.txt` | 46 constraint tests and the output of a full Phase 1 run |
| `java/` | The application (Maven project) |
| `java/config/db.properties.example` | Template for the connection settings |
| `java/src/main/java/edu/ucr/cs166/gpuhub/` | `db/` connections, transactions, error messages · `dao/` SQL for each table · `service/` multi-statement transactions, slot finder · `entity/` records · `ui/` Swing screens |
| `java/src/test/java/…` | `DaoTestMain`, `BookingTestMain`, `ErrorTestMain` |
| `docs/final_report.md` | Final report |
| `docs/testing_checklist.md`, `docs/screenshots/` | Test cases with results and screenshots |
| `docs/booking_demo.md` | Step-by-step demo of the booking transaction |
| `docs/advanced_feature.md` | The slot finder |
| `docs/indexing_results.md`, `docs/indexing_output.txt` | Index analysis and its full output |
| `docs/SCHEMA_CHANGES.md` | Schema changes since Phase 1 (none) |
| `docs/gpuhub_er_diagram.pdf`, `docs/er_diagram.*` | ER diagram (regenerating it needs Node.js and Playwright) |

## Error codes raised by the database

The triggers raise these SQLSTATEs; the app turns them into the messages in brackets.

| SQLSTATE | Meaning |
|---|---|
| GH001 | GPU already booked for an overlapping window ("GPU N is already booked during that time.") |
| GH002 | GPU in maintenance or retired, or its node not UP |
| GH003 | Group's weekly GPU-hour quota exceeded |
| GH004 | Reservation without a GPU (checked at COMMIT) |
| GH005 | Job outside its reservation's window, or under a cancelled reservation |
| GH006 | Model version not verified for the job's environment |
| GH007 | Staged checkpoints exceed the node's NVMe capacity |
| GH008 | A group's PI must be Faculty |
