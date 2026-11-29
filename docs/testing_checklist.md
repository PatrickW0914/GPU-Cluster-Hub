# Testing checklist

Test cases for the GPU Cluster Hub app, grouped the way the course lists error handling:
successful operations, invalid input, constraint violations (duplicates, missing references,
deleting referenced records, business rules), failed transactions, database connection errors,
and security.

**Setup for every row:** small dataset in database `gpuhub` (freshly loaded), the app started from
`java/` with `java -jar target/gpuhub.jar`, clock at the demo snapshot **2026-11-02 09:00**.
Last full run: **2026-11-28**, PostgreSQL 16, Java 17, macOS.

**How to read a row:** *Expected* is what the app should do. *Actual* is what happened when the row
was run, in the GUI unless it says otherwise. Messages are quoted exactly. "Input warning" means the
yellow **Please check your input** dialog: the form stays open and nothing is sent to the database.
"Database error" means the red dialog with the friendly message in bold and PostgreSQL's own text in
gray under it: the form stays open with what you typed.

**Screenshots** are in `docs/screenshots/`, named after the row (`C21.png`, or `D07_status.png` and
`D07_dialog.png` when a row has several). They were taken by scripts that drive the app on
2026-11-28. A dialog screenshot shows only the dialog. Rows without one can be captured by hand
with the same naming. `docs/screenshots/screens/` has one view of every screen for the report.

**Automated tests** (run from `java/` after `mvn -q package`). Rows that are also covered by one of
them name it, for example *ErrorTestMain E06*.

```bash
psql -d gpuhub -f ../tests/constraint_tests.sql      # 46 passed, 0 failed (database rules)
java -cp target/gpuhub.jar:target/test-classes edu.ucr.cs166.gpuhub.DaoTestMain       # 70 passed
java -cp target/gpuhub.jar:target/test-classes edu.ucr.cs166.gpuhub.BookingTestMain   # 27 passed
java -cp target/gpuhub.jar:target/test-classes edu.ucr.cs166.gpuhub.ErrorTestMain     # 30 passed
```

`ErrorTestMain` (new in this milestone) makes every error code from the CLAUDE.md table happen once
through the same DAO and service code the screens use, checks the exact friendly message, and rolls
every case back. Its last check confirms that the row count of every table is unchanged.

---

## 1. Successful operations

| ID | Action | Expected result | Actual result | Screenshot |
|---|---|---|---|---|
| S01 | Start the app with PostgreSQL running. | Status bar: green "● Connected to gpuhub as …"; right side "Current time: 2026-11-02 09:00 (demo snapshot)". | Pass, as expected. | [S01.png](screenshots/S01.png) |
| S02 | Open every tab and click **Search** with no filters. | Users 71, Research groups 6, Memberships 81, Nodes 12, GPU types 7, GPUs 66, Models 28, Model versions 34, Environments 12, Compatibility 85, Staged copies 80, Reservations 2367, Jobs 5573, Model loads 6780 rows. | Pass, all 14 counts match. | [S02.png](screenshots/S02.png) |
| S03 | Users: Group filter = Smart Mobility Lab, Search; then also Role = Faculty. | 18 rows; then 1 row. | Pass: 18, then 1. | [S03.png](screenshots/S03.png) |
| S04 | Users: **Add** `zzgui1` / Test User / `zzgui1@example.edu` / Faculty; then **Edit** it (set inactive); then **Delete** it. | Green "✓ User zzgui1 added." / "… updated." / "… deleted."; list refreshes (71 → 72 → 71). | Pass. | [S04.png](screenshots/S04.png) |
| S05 | Research groups: **Add** group "ZZ Gui Lab 2" with a Faculty PI. (Transaction 2: group + PI membership.) | "✓ Research group … added."; the Memberships tab shows the PI as Manager of the new group. | Pass: group and Manager membership both saved. | [S05.png](screenshots/S05.png) |
| S06 | Inventory: add node `zz-gui-01`, a GPU type, and a GPU in slot 0; edit each; delete GPU, type, node. | Each step shows its ✓ message; deleting the node also removes its staged copies after a warning. | Pass. | [S06.png](screenshots/S06.png) |
| S07 | Catalog: add model `ZZ-M`, version `v1`, environment `zz-env`, compatibility record, staged copy; rename the version tag to `v2`. | Each step shows its ✓ message; the rename carries over to the staged copy and compatibility record. | Pass: rename cascaded to both. | [S07.png](screenshots/S07.png) |
| S08 | Jobs: add job `zz-job` in a CONFIRMED reservation with times inside it; Model loads: add a verified version for it. | "✓ Job zz-job added." / "✓ Model load … added." | Pass. | [S08.png](screenshots/S08.png) |
| S09 | **Book GPUs**: `tkumar819`, 2026-11-03 10:00–14:00, `gpu-a100-02`, tick GPUs 25 and 26, purpose "Demo 1". (Transaction 1, `docs/booking_demo.md` step 1.) | "✓ Reservation N booked: GPU 25, GPU 26."; rows 2367 / 5157 → 2368 / 5159; quota line 385.0 → 393.0 of 600.0. | Pass: counts and quota as expected. | [S09_before.png](screenshots/S09_before.png), [S09_booked.png](screenshots/S09_booked.png) |
| S10 | Reservations: select a future CONFIRMED booking that has a running job, edit its times (keeping the job inside), then **Cancel booking**. | "✓ Reservation N updated."; a warning that its jobs will be cancelled too; after confirming, the status is CANCELLED, the job is CANCELLED, and its GPUs show Free again in Book GPUs. | Pass. | [S10.png](screenshots/S10.png) |
| S11 | **Queries & Reports**: run Q1–Q8 with the default inputs. | Q1 3, Q2 6, Q3 5, Q4 12, Q5 18, Q6 10, Q7 6, Q8 3 rows. **Show SQL** shows the query without psql-only lines. | Pass, all eight. | [S11_Q1.png](screenshots/S11_Q1.png), [S11_Q2.png](screenshots/S11_Q2.png), [S11_Q3.png](screenshots/S11_Q3.png), [S11_Q4.png](screenshots/S11_Q4.png), [S11_Q5.png](screenshots/S11_Q5.png), [S11_Q6.png](screenshots/S11_Q6.png), [S11_Q7.png](screenshots/S11_Q7.png), [S11_Q8.png](screenshots/S11_Q8.png), [S11_show_sql.png](screenshots/S11_show_sql.png) |
| S12 | **Slot finder**: Llama-3.1-70B-Instruct : bf16, 6 hours, 7 days, **Find slots**, then **Book this slot** for `tkumar819`. | 6 slots, first one GPU 25 + GPU 26 (160 GB); booking shows "… booked: GPU 25, GPU 26 on gpu-a100-02." | Pass. | [S12_book_dialog.png](screenshots/S12_book_dialog.png), [S12_slots.png](screenshots/S12_slots.png) |
| S13 | Tick **Use real time**, then untick. | Clock shows today's date with "(real)", then the demo snapshot again. | Pass. | |

## 2. Invalid input caught by the app (nothing reaches the database)

| ID | Action | Expected result | Actual result | Screenshot |
|---|---|---|---|---|
| V01 | Add user with NetID left blank. | Input warning "NetID is required." | Pass. | |
| V02 | Add user with NetID `Bad NetID`. | Input warning "NetID must be 3-20 lowercase letters or digits, starting with a letter." | Pass. | |
| V03 | Add user with email `abc`. | Input warning "Enter a valid email address, such as name@example.edu." | Pass. | |
| V04 | Add user with an 81-character full name. | Input warning "Full name can have at most 80 characters." | Pass. | |
| V05 | Add group with quota `0`, then `abc`; then with no PI chosen. | "Weekly GPU-hour quota must be more than 0 and at most 10000." / "Weekly GPU-hour quota must be a number." / "PI is required." | Pass, all three. | |
| V06 | Add node with CPU cores `0`; Local NVMe `1.234`; Max CUDA `25`; Rack longer than 10 characters. | "CPU cores must be between 1 and 512." / "Local NVMe can have at most 2 decimal places." / "Max CUDA version must be between 9.0 and 20.0." / "Rack can have at most 10 characters." | Pass, all four. | |
| V07 | Add GPU type with compute capability `8.66`, then `100`. | "Compute capability can have at most 1 decimal place." / "Compute capability must be less than 100." | Pass. | |
| V08 | Add GPU with slot `16`; Installed on `2026-13-01`. | "Slot must be between 0 and 15." / "Installed on must be a date like 2026-11-02." | Pass. | |
| V09 | Add model with source URL `ftp://x`; add environment with Python `3`; add staged copy with path `data/x`. | "Source URL must start with http:// or https://." / "Python version must look like 3.11." / "Local path must start with /." | Pass, all three. | |
| V10 | Add model version with Parameters `0`, then `1.2345`. | "Parameters must be more than 0." / "Parameters can have at most 3 decimal places." | Pass. | |
| V11 | Add job with reservation number `abc`; a COMPLETED job with exit code 1; start before submit; GPU utilization 120. | "Reservation number must be a whole number." / "COMPLETED jobs need exit code 0; FAILED jobs need a non-zero exit code." / "A job can't start before it is submitted." / "GPU utilization must be between 0 and 100." | Pass, all four. | |
| V12 | Book GPUs: end before start; 73 hours long; start 2026-11-02 07:00 (2 h before the clock); start `tomorrow`. | "A reservation must end after it starts." / "Reservations can't exceed 72 hours." / "A reservation can't start more than 1 hour before it is created." / "Start must be a date and time like 2026-11-02 09:00." | Pass, all four. | |
| V13 | Book GPUs with no GPU ticked; with Purpose blank; with no user. | "Select at least one GPU." / "Purpose is required." / "User is required." | Pass, all three. | |
| V14 | Reservations: select a CANCELLED booking and click **Edit**. | Input warning "This booking is already CANCELLED." | Pass. | |
| V15 | Reservations search with From after To. | Input warning "From must be before To." | Pass. | |
| V16 | Queries: Q8 with Hours blank, `x`, `0`, `73`; Current time `now`. | "Hours is required." / "Hours must be a whole number." / "Hours must be between 1 and 72." (twice) / "Current time must be a date and time like 2026-11-02 09:00." | Pass, all five. | |
| V17 | Slot finder: Hours `0`; Days `0`; Days `x`; no model version. | "Hours must be between 1 and 72." / "Days must be between 1 and 60." / "Days must be a whole number." / "Model version is required." | Pass, all four. | |

## 3. Constraint violations caught by the database

### 3a. Duplicates (SQLSTATE 23505)

| ID | Action | Expected result | Actual result | Screenshot |
|---|---|---|---|---|
| C01 | Add user with NetID `dshah326` (exists). | Database error "A user with that NetID already exists." | Pass; detail: duplicate key … "uq_user_netid". *ErrorTestMain E01* | |
| C02 | Add user with an existing email. | "A user with that email already exists." | Pass. | |
| C03 | Add group with an existing name. | "A research group with that name already exists." | Pass. *E02* | |
| C04 | Memberships: add a user to a group they are already in. | "That user is already a member of this group." | Pass. *E03* | |
| C05 | Add node with an existing hostname; GPU with an existing serial; GPU in an occupied slot. | "A node with that hostname already exists." / "A GPU with that serial number already exists." / "That slot on the node already holds a GPU." | Pass, all three. *E04* | |
| C06 | Add GPU type / model / environment with an existing name; environment with an existing container image. | "A GPU type with that name already exists." / "A model with that name already exists." / "An environment with that name already exists." / "An environment with that container image already exists." | Pass, all four. | [C06.png](screenshots/C06.png) |
| C07 | Add a version tag the model already has; stage the same version on the same node; reuse a node path; verify the same version for the same environment twice; load the same version in a job twice. | "That model already has a version with this tag." / "That model version is already staged on this node." / "Another checkpoint already uses that path on this node." / "That model version is already verified for this environment." / "That job already loads this model version." | Pass, all five. | |

### 3b. References to records that don't exist (23503, child side)

| ID | Action | Expected result | Actual result | Screenshot |
|---|---|---|---|---|
| C08 | Jobs: add a job with reservation number `999999`. | "Referenced record doesn't exist: there is no reservation with that number." | Pass. *E07* | |
| C09 | Model loads: add a load for job number `999999`. | "Referenced record doesn't exist: there is no job with that number." | Pass. | |
| C10 | Research groups: edit a group and choose as PI a Faculty user who is not a member of it. (Checked at COMMIT.) | "Referenced record doesn't exist: the PI must be a member of the group." Group unchanged. | Pass. *E08* | [C10.png](screenshots/C10.png) |
| C11 | Book for a group the user is not in. | The GUI only lists the user's own groups, so it cannot be entered. The database still refuses it: "Referenced record doesn't exist: that user is not a member of that group." | GUI: only own groups listed. Database: Pass, *ErrorTestMain E06*. | |
| C12 | Add a GPU on a node that doesn't exist. | GUI only offers existing nodes. Database: "Referenced record doesn't exist." | Database: Pass, *ErrorTestMain E05*. | |

### 3c. Deleting records that are still referenced (23503, parent side)

Each dialog also says what to do instead (the hint is the second line).

| ID | Action | Expected result | Actual result | Screenshot |
|---|---|---|---|---|
| C13 | Delete a user who has reservations. | "Can't delete: this record is still referenced by reservations." Hint: deactivate the user instead. | Pass. | [C13.png](screenshots/C13.png) |
| C14 | Delete a user who maintains a model. | "… referenced by models." Hint: choose another maintainer. | Pass. *E10* | |
| C15 | Delete a research group that has reservations. | "… referenced by reservations." Hint: kept for the usage reports. | Pass. | [C15.png](screenshots/C15.png) |
| C16 | Memberships: delete the PI's own membership. | "… referenced by research groups." Hint: choose another PI first. | Pass. | |
| C17 | Delete a node that has GPUs. | "… referenced by GPUs." Hint: set Status to DOWN. | Pass. *E09* | [C17.png](screenshots/C17.png) |
| C18 | Delete a GPU type that GPUs use; delete a GPU that has reservations. | "… referenced by GPUs." (change their type or delete them first) / "… referenced by reservations." (retire it instead) | Pass, both. | [C18_gpu.png](screenshots/C18_gpu.png), [C18_gpu_type.png](screenshots/C18_gpu_type.png) |
| C19 | Delete a model, or a model version, that jobs have loaded. | "… referenced by jobs that load it." Hint: mark its versions as deprecated. | Pass, both. | [C19.png](screenshots/C19.png) |
| C20 | Delete an environment that jobs used; delete a reservation that has jobs. | "… referenced by jobs." (use the Compatibility tab / use **Cancel booking**) | Pass, both. *E11* | |

### 3d. Business rules enforced by triggers (GH001–GH008) and checks (23514)

| ID | Action | Expected result | Actual result | Screenshot |
|---|---|---|---|---|
| C21 | Book GPU 25 for a time it is already booked. | GH001 "GPU 25 is already booked during that time." Detail names the other reservation. | Pass. *E17* | [C21.png](screenshots/C21.png) |
| C22 | Book a GPU on a node in DRAIN, or a GPU in maintenance. | GH002 "That GPU is in maintenance/retired or its node isn't UP." | Pass. *E18* | [C22.png](screenshots/C22.png) |
| C23 | Book more GPU-hours than the group has left this week (`booking_demo.md` step 3). | GH003 "This booking would exceed your group's weekly GPU-hour quota." Detail: "Group 4 would use 307.0 GPU-hours in week of 2026-11-02, quota is 300.0". | Pass. *E19* | [C23.png](screenshots/C23.png) |
| C24 | A reservation with no GPU. | The GUI refuses it first (V13). The database raises GH004 "Select at least one GPU." at COMMIT. | GUI: Pass. Database: Pass, *E20* and *BookingTestMain*. | |
| C25 | Add a job that starts after its reservation ends; add a job to a CANCELLED reservation; edit a reservation so that its job falls outside it. | GH005 "Job times must fall within the reservation." / "That reservation is cancelled, so no job can run in it." / "Job times must fall within the reservation." | Pass, all three. *E21* | [C25.png](screenshots/C25.png) |
| C26 | Load a model version not verified for the job's environment; change a job's environment to one that doesn't support its loads. | GH006 "That model version isn't verified for this environment." (both) | Pass, both. *E22* | [C26.png](screenshots/C26.png) |
| C27 | Stage a checkpoint that doesn't fit on the node; lower a node's NVMe below what is staged on it. | GH007 "Not enough NVMe space on that node." Detail: "Node 12 would hold 545.83 GB of checkpoints, capacity is 480.00 GB". | Pass, both. *E23* | [C27_node_nvme.png](screenshots/C27_node_nvme.png), [C27_stage.png](screenshots/C27_stage.png) |
| C28 | Change the role of a group's PI from Faculty to PhD. | GH008 "A group's PI must be a Faculty user." Detail: "User 1 is the PI of a group and must remain Faculty". | Pass. *E24* (new group with a PhD PI) | [C28.png](screenshots/C28.png) |
| C29 | Values the GUI already refuses (V02, V12) sent straight to the database. | 23514 with the same wording as the GUI, e.g. "Reservations can't exceed 72 hours."; a too-long value gives 22001 "A value is too long for its field." | Database: Pass, *E13–E16*, *E12* (23502 "Field full name is required."). | |

## 4. Failed transactions (all or nothing)

| ID | Action | Expected result | Actual result | Screenshot |
|---|---|---|---|---|
| T01 | Book GPU 27 (free) and GPU 30 (booked) together (`booking_demo.md` step 2). | GH001 for GPU 30 with "The whole booking was rolled back, so nothing was saved."; rows stay 2368 / 5159; GPU 27 is still Free, although its row was inserted before GPU 30 failed. | Pass: counts unchanged in the database and on screen; GPU 27 still Free. | [T01_after.png](screenshots/T01_after.png), [T01_dialog.png](screenshots/T01_dialog.png) |
| T02 | Book 6 GPUs x 8 h when only 41 GPU-hours are left (`booking_demo.md` step 3). | GH003 on the 6th GPU; the 5 GPU rows already inserted and the reservation are rolled back; counts unchanged. | Pass: 2368 / 5159 before and after. | |
| T03 | Create a group whose PI membership fails, or with no PI membership. | Neither the group nor the membership is saved. | Pass, *DaoTestMain* ("bad membership undoes the group insert", "group without its PI membership fails at commit"). | |
| T04 | Edit a reservation's times so that its job would be outside them. | GH005; the reservation keeps its old times. | Pass (GUI); *BookingTestMain* "refused edit keeps the old times (job)". | |
| T05 | 8 bookings of the same GPU at the same moment. | 1 succeeds, 7 get GH001, no deadlock. | Pass, *BookingTestMain*. | |
| T06 | Connection cut between an INSERT and COMMIT (what stopping PostgreSQL does to an open connection). | 57P01 "The database server was stopped or restarted, so this action was not completed. Start PostgreSQL and try again."; the inserted row is not kept. | Pass, *ErrorTestMain E29* (uses `pg_terminate_backend`). | |
| T07 | Run all automated tests, then compare every table with a fresh load of the sample data. | All tests pass and leave no rows behind. | Pass: all 15 tables identical to a fresh load (row counts and checksums). | |

## 5. Database connection and setup errors

| ID | Action | Expected result | Actual result | Screenshot |
|---|---|---|---|---|
| D01 | With the app open, stop PostgreSQL: `brew services stop postgresql@16`. | Within about 10 s the status bar turns red: "● Not connected". The window keeps working. | Pass (turned red within 12 s). | [D01.png](screenshots/D01.png) |
| D02 | While stopped: Users → **Search**. | Database error "Can't reach the database — check config/db.properties and that PostgreSQL is running." Detail: "Connection to localhost:5432 refused …". The table keeps the old rows. | Pass. | [D02.png](screenshots/D02.png) |
| D03 | While stopped: Research groups → **Add**. | Same dialog; the form does not open (it needs the PI list first). | Pass. | [D03.png](screenshots/D03.png) |
| D04 | While stopped: open Queries & Reports for the first time and click **Run**. | Red line "Can't reach the database …"; Run says "The list of choices for Model version could not be loaded from the database. Check that PostgreSQL is running, then open this screen again." | Pass (fixed in this milestone; it used to say "Model version is required."). | [D04.png](screenshots/D04.png) |
| D05 | Start PostgreSQL again: `brew services start postgresql@16`. | Status bar green again within about 10 s; Search works. The app does not need a restart, because every action opens its own connection. | Pass. | [D05.png](screenshots/D05.png) |
| D06 | Start the app with PostgreSQL stopped. | Status bar "● Not connected"; Search shows "Can't reach the database …". | Pass (also *E25*). The screenshot points db.url at an unused port, which the app sees exactly like a stopped server. | [D06_dialog.png](screenshots/D06_dialog.png), [D06_status.png](screenshots/D06_status.png) |
| D07 | Wrong database name: `GPUHUB_DB_URL=jdbc:postgresql://localhost:5432/gpuhub_no_such_db`. | "That database doesn't exist — check the database name in db.url in config/db.properties, or create it (createdb gpuhub)." | Pass (fixed in this milestone; before: "Unexpected database error (code 3D000)"). *E26* | [D07_dialog.png](screenshots/D07_dialog.png), [D07_status.png](screenshots/D07_status.png) |
| D08 | Database without our tables: `GPUHUB_DB_URL=jdbc:postgresql://localhost:5432/postgres`. | Status bar "● Connected to postgres as …, but the GPU Cluster Hub tables are missing"; Search: "The GPU Cluster Hub tables are missing from this database — check db.url, or load sql/01_schema.sql and data/load_data.sql into it." | Pass (fixed in this milestone; before: green status bar and "Unexpected database error (code 42P01)"). *E28* | [D08_dialog.png](screenshots/D08_dialog.png), [D08_status.png](screenshots/D08_status.png) |
| D09 | Database user that doesn't exist: `GPUHUB_DB_USER=zz_no_such_role`. | "The database refused the login — check db.user and db.password in config/db.properties." | Pass (fixed in this milestone; before: code 28000). *E27* | [D09_dialog.png](screenshots/D09_dialog.png), [D09_status.png](screenshots/D09_status.png) |
| D10 | Wrong password. | Same message as D09 (SQLSTATE 28P01). | **Not tested on this machine**: Homebrew's PostgreSQL uses `trust` authentication for local connections, so it ignores passwords. The mapping is the same code path as D09. | |
| D11 | No `config/db.properties` and no environment variables (start from another folder). | "Can't reach the database …" with the detail "Missing database setting db.url: copy config/db.properties.example to config/db.properties and fill it in, or set GPUHUB_DB_URL." | Pass. | [D11_dialog.png](screenshots/D11_dialog.png), [D11_status.png](screenshots/D11_status.png) |

## 6. Security

| ID | Check | Expected result | Actual result | Screenshot |
|---|---|---|---|---|
| X01 | Every SQL statement is a PreparedStatement: `grep -rn "createStatement\|prepareStatement" java/src/main`. | No `createStatement`. Only `Dao.prepare` (used by every DAO) and `SmokeTest` call `prepareStatement`; values are bound with `setObject`. | Pass. The only text joined into SQL is fixed text from the code: `Filter` adds conditions written in the DAOs, and `SqlFile` turns `:'name'` into `?`. | |
| X02 | Users search for `' OR '1'='1`, then `'; DROP TABLE cluster_user; --`. | 0 rows, no error; the table is still there (71 users after Clear). | Pass. | [X02.png](screenshots/X02.png) |
| X03 | Users search for `_`, then `%`. | 0 rows: LIKE wildcards are matched literally, not as "any character". | Pass. | |
| X04 | No SQL in UI classes: no `java.sql.Connection`, `PreparedStatement`, `ResultSet` or SQL keywords under `ui/`. | Nothing found. | Pass. | |
| X05 | No credentials in the repository: `git ls-files`, `git log --all -- java/config/db.properties`, `git grep -i password`. | Only `db.properties.example` with placeholders is tracked; `db.properties` was never committed and is in `.gitignore`; no password in any source file. `DbConfig.toString()` leaves out the password. | Pass. | |
| X06 | Settings from environment variables override the file (`GPUHUB_DB_URL`, `GPUHUB_DB_USER`, `GPUHUB_DB_PASSWORD`). | The app uses the variable's value. | Pass (D07–D09 use them). | |

---

## Gaps found and fixed in this milestone

| Gap | Before | Fix |
|---|---|---|
| Wrong database name, unknown user, wrong password | "Unexpected database error (code 3D000 / 28000)" | `SqlErrors` names the setting to fix (D07, D09, D10). |
| Connected to a database without the gpuhub tables | Green status bar, then "Unexpected database error (code 42P01)" on every screen | Status bar checks for the tables (`Database.hasTables`); `SqlErrors` message for 42P01 (D08). |
| PostgreSQL stopped while a connection was open | "Unexpected database error (code 57P01)" | `SqlErrors` message for 57P01–57P03 (T06). |
| A dropdown that could not be loaded because the database was down | "Model version is required." | `ChoiceBox` remembers whether its list was loaded; `Inputs.requiredChoice` says so (D04). |
| A value PostgreSQL cannot store (class 22), a serialization failure (40001), an error from the app itself | "Unexpected database error (code …)" | Readable messages; the forms already check these, so the database message is a fallback (C29). |

## Known limits (not errors, but worth knowing in the demo)

- Wrong-password handling (D10) cannot be shown on a `trust`-authenticated local PostgreSQL.
- When a node goes DOWN or a GPU into MAINTENANCE, existing future bookings on it are not
  cancelled; only new bookings are refused (GH002).
- `ck_job_exit` allows a COMPLETED or FAILED job with no exit code (NULL), because a CHECK
  constraint passes when its condition is NULL.
- GH007 is checked when a copy is staged or the node's NVMe changes, but not when a staged
  version's checkpoint size is edited later.
