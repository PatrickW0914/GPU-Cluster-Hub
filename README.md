# GPU Cluster Hub 
-- UC Riverside CS 166 final project by Patrick Wang and Devin Phung

A PostgreSQL database and Java desktop application for a shared graduate-student GPU cluster: a
catalog of AI models and their checkpoints, the hardware inventory, GPU reservations with conflict
detection and weekly group quotas, jobs, reports, and a slot finder.

## Setup instructions for Mac users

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

To reset the data later, re-run the second and third commands.

### 5. Tell the program how to connect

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

### 6. Build and run

```bash
cd java
mvn -q package                 # builds target/gpuhub.jar (the first build downloads Maven plugins)
java -jar target/gpuhub.jar
```

### 7. Run the tests (optional)

From `java/`, after `mvn -q package`:

```bash
java -cp target/gpuhub.jar edu.ucr.cs166.gpuhub.SmokeTest                                # Connected. ai_model rows: 28
java -cp target/gpuhub.jar:target/test-classes edu.ucr.cs166.gpuhub.DaoTestMain       # 70 passed, 0 failed
java -cp target/gpuhub.jar:target/test-classes edu.ucr.cs166.gpuhub.BookingTestMain   # 27 passed, 0 failed
java -cp target/gpuhub.jar:target/test-classes edu.ucr.cs166.gpuhub.ErrorTestMain     # 30 passed, 0 failed
```
