# GPU Cluster Hub 
-- UC Riverside CS 166 final project by Patrick Wang and Devin Phung

A PostgreSQL database and Java desktop application for a shared graduate-student GPU cluster: a
catalog of AI models and their checkpoints, the hardware inventory, GPU reservations with conflict
detection and weekly group quotas, jobs, reports, and a slot finder.

Pick the guide for your computer: [Mac](#setup-instructions-for-mac-users) or
[Windows](#setup-instructions-for-windows-users).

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
From `gpu-cluster-hub/`

```bash
psql -d gpuhub -f tests/demo_cases.sql
```


From `java/`, after `mvn -q package`:

```bash
java -cp target/gpuhub.jar edu.ucr.cs166.gpuhub.SmokeTest                                # Connected. ai_model rows: 28
java -cp target/gpuhub.jar:target/test-classes edu.ucr.cs166.gpuhub.DaoTestMain       # 70 passed, 0 failed
java -cp target/gpuhub.jar:target/test-classes edu.ucr.cs166.gpuhub.BookingTestMain   # 27 passed, 0 failed
java -cp target/gpuhub.jar:target/test-classes edu.ucr.cs166.gpuhub.ErrorTestMain     # 30 passed, 0 failed
```
## Setup instructions for Windows users

These steps work on Windows 10 and Windows 11. Run every command in **PowerShell** (press the
Windows key, type `PowerShell`, and open it). Do not use the old Command Prompt.

### 1. Install the tools

Windows comes with `winget`, a tool that installs programs for you (check with `winget --version`).
Install Git, PostgreSQL 16 and Java 17 with it. If Windows asks "Do you want to allow this app to make
changes?", click **Yes**. If winget asks you to accept terms, type `Y`.

```powershell
winget install --id Git.Git -e
winget install --id PostgreSQL.PostgreSQL.16 -e
winget install --id EclipseAdoptium.Temurin.17.JDK -e
```

The PostgreSQL install also starts the database for you and makes a database user named `postgres`
with the password `postgres`. (If you used the installer from the PostgreSQL website instead, the
password is the one you typed during the install.)

Maven has no winget package, so download it and unzip it into a `tools` folder in your home folder:

```powershell
Invoke-WebRequest https://archive.apache.org/dist/maven/maven-3/3.9.9/binaries/apache-maven-3.9.9-bin.zip -OutFile "$env:TEMP\maven.zip"
Expand-Archive "$env:TEMP\maven.zip" -DestinationPath "$env:USERPROFILE\tools"
```

Windows does not put PostgreSQL and Maven on the PATH by itself, and it does not set `JAVA_HOME`.
Run this block once to save those settings, then **close PowerShell and open a new window**:

```powershell
$jdk = (Get-ChildItem "C:\Program Files\Eclipse Adoptium" -Directory -Filter "jdk-17*" | Select-Object -First 1).FullName
$oldPath = [Environment]::GetEnvironmentVariable("Path", "User")
$newPath = "C:\Program Files\PostgreSQL\16\bin;$jdk\bin;$env:USERPROFILE\tools\apache-maven-3.9.9\bin;$oldPath"
[Environment]::SetEnvironmentVariable("Path", $newPath, "User")
[Environment]::SetEnvironmentVariable("JAVA_HOME", $jdk, "User")
[Environment]::SetEnvironmentVariable("PGUSER", "postgres", "User")          # psql logs in as postgres
[Environment]::SetEnvironmentVariable("PGCLIENTENCODING", "UTF8", "User")    # read the .sql files as UTF-8
```

Check them in the **new** window:

```powershell
psql --version     # psql (PostgreSQL) 16.x
java -version      # openjdk version "17.x"
mvn -version       # Apache Maven 3.9.9 ... Java version: 17.x
```

### 2. Check that PostgreSQL is running

```powershell
pg_isready         # "accepting connections"
```

PostgreSQL runs as a Windows service and starts again after every reboot. If `pg_isready` says
"no response", open PowerShell as administrator (right-click it, **Run as administrator**) and run
`Start-Service postgresql-x64-16`.

### 3. Get the code

```powershell
git clone https://github.com/PatrickW0914/GPU-Cluster-Hub.git
cd GPU-Cluster-Hub
```

Run every remaining command from this folder, except where it says `cd java`.

### 4. Create and load the database

These are the same commands as on a Mac. Each one asks for the `postgres` password (`postgres`
if you used winget). Nothing shows on the screen while you type it; that is normal.

```powershell
createdb gpuhub
psql -d gpuhub -f sql/01_schema.sql           # creates schema gpuhub: 15 tables, triggers, views, indexes
psql -d gpuhub -f data/load_data.sql          # sample data; must show COMMIT (then ANALYZE) and no ERROR
psql -d gpuhub -f tests/constraint_tests.sql  # optional check: ends with 46 passed, 0 failed
```

If psql prints `WARNING: Console code page (437) differs from Windows code page (1252)`, you can
ignore it.

To reset the data later, re-run the second and third commands.

### 5. Tell the program how to connect

```powershell
copy java\config\db.properties.example java\config\db.properties
notepad java\config\db.properties
```

In Notepad, set these lines and save:

```properties
db.url=jdbc:postgresql://localhost:5432/gpuhub?currentSchema=gpuhub
db.user=postgres
# the postgres password: "postgres" if you installed with winget
db.password=postgres
```

### 6. Build and run

```powershell
cd java
mvn -q package                 # builds target\gpuhub.jar (the first build downloads Maven plugins)
java -jar target\gpuhub.jar
```

### 7. Run the tests (optional)

From `java\`, after `mvn -q package`. On Windows, the list of jar files and folders after `-cp` is
split with `;` instead of `:`, and it must be inside quotes in PowerShell:

```powershell
java -cp target\gpuhub.jar edu.ucr.cs166.gpuhub.SmokeTest                                   # Connected. ai_model rows: 28
java -cp "target\gpuhub.jar;target\test-classes" edu.ucr.cs166.gpuhub.DaoTestMain       # 70 passed, 0 failed
java -cp "target\gpuhub.jar;target\test-classes" edu.ucr.cs166.gpuhub.BookingTestMain   # 27 passed, 0 failed
java -cp "target\gpuhub.jar;target\test-classes" edu.ucr.cs166.gpuhub.ErrorTestMain     # 30 passed, 0 failed
```

### If something goes wrong on Windows

- **`psql` (or `mvn`) "is not recognized"**: you are still in the old PowerShell window. Close it and
  open a new one. If it still fails, check that `C:\Program Files\PostgreSQL\16\bin\psql.exe` exists.
- **`password authentication failed for user "postgres"`**: type the password you set when PostgreSQL
  was installed, and put the same one in `db.properties`.
- **`java -version` shows a version other than 17**: another Java comes first on your PATH. Run
  `where.exe java` to see which one, and uninstall the other Java from **Settings > Apps** if you
  do not need it.
- **`ClassNotFoundException` when running a test**: the `-cp` list uses `:` or is missing the quotes.
  Use `"target\gpuhub.jar;target\test-classes"` as shown above.
