# Demo script (15 minutes + Q&A)

Two presenters: **A** = *[name]*, **B** = *[name]*. Each segment says who talks, what to click, what
the audience should see, and which code to point at if asked. Talking points are prompts, not lines to
read out. Every value below was checked on freshly loaded data.

| Time | Who | Segment |
|---|---|---|
| 0:00–1:30 | A | 1. Problem and users |
| 1:30–4:00 | A | 2. Database design |
| 4:00–6:00 | B | 3. GUI tour; insert, search, update, delete |
| 6:00–7:00 | B | 4. Integrity and error handling |
| 7:00–8:45 | A | 5. Multi-table join (Q1) and aggregate (Q2) |
| 8:45–11:15 | B | 6. Booking transaction and rollback |
| 11:15–12:45 | A | 7. Slot finder |
| 12:45–14:30 | B | 8. Indexing results |
| 14:30–15:00 | A | 9. Wrap-up |

---

## Before the demo (10 minutes before)

1. **Reset the data** so the numbers below match (from the repo root):

   ```bash
   psql -d gpuhub -f sql/01_schema.sql
   psql -d gpuhub -f data/load_data.sql        # shows COMMIT, no ERROR
   ```

2. **Build and start the app** (Java 17 must be first on the PATH: `java -version`):

   ```bash
   cd java && mvn -q package && java -jar target/gpuhub.jar
   ```

   Check: status bar green "● Connected to gpuhub as …", time "2026-11-02 09:00 (demo snapshot)".

3. **Open these beforehand**, so there is no searching during the demo:
   - `docs/gpuhub_er_diagram.pdf`
   - `docs/indexing_results.md` (preview mode, scrolled to the Summary table)
   - A Terminal in the repo root with this command typed in (the row counts for segment 6):

     ```bash
     psql -d gpuhub -c "SELECT (SELECT COUNT(*) FROM gpuhub.reservation) AS reservations, (SELECT COUNT(*) FROM gpuhub.reservation_gpu) AS reservation_gpus"
     ```

   - A second Terminal tab with `psql -X -d gpuhub_large -c '\timing on' -f sql/queries/Q6.sql` typed in (segment 8).
     Skip it if `gpuhub_large` isn't loaded on the demo laptop.

4. Make the app window large enough for the tables, and the font big enough to read from the back.

---

## 1. Problem and users (A, 1:30)

**Show:** the app on the Catalog screen.

- Our department shares a GPU cluster: 12 nodes, 66 GPUs of 7 types. Today it runs on a spreadsheet
  and chat messages. Result: double-booked GPUs, groups using more than their share, disks full of
  checkpoints nobody uses, no record of who ran what.
- Running a model needs four things to line up: the checkpoint is **staged** on a node's disk, a
  software environment is **verified** for it, the node's **CUDA** driver supports that environment, and
  enough **GPUs** are free for long enough. Our database knows all four.
- **Users:** researchers book GPUs and find models; PIs manage their group and quota and read reports;
  admins maintain the inventory and catalog.
- Stack: PostgreSQL 16, Java 17 with JDBC, Swing. The sample data is a snapshot at 2026-11-02 09:00, so
  the app has its own clock (bottom right). Every time-dependent query takes that time as a parameter.

## 2. Database design (A, 2:30)

**Show:** `gpuhub_er_diagram.pdf`, then the table list in section 2.3 of the report if needed.

- **15 tables**: 10 entities and 5 many-to-many relationships. Point at:
  - **ModelVersion** is a **weak entity**: a checkpoint is identified by its model plus a version tag,
    for example `Llama-3.1-8B-Instruct : bf16`.
  - **Books attaches to the aggregation of MemberOf**: a reservation is made by a *membership*
    (user, group). So "you can only book for your own group" is a **foreign key**, not program code.
  - The M:N relationships carry data: Hosts (path on the node's disk), CompatibleWith (date verified),
    Loads (how a job uses a model).
- **Normalization:** every table is in BCNF. Every determinant is a key. Example: `job` stores only
  `reservation_id`, not the user or group, which follow from the reservation. GPU-hours are computed by
  a view, never stored.
- **Rules the database enforces itself:** 40 CHECK constraints and 11 triggers with our own error codes
  GH001–GH008: no double booking, GPU must be bookable, weekly quota, at least one GPU per reservation,
  job inside its reservation, model verified for the job's environment, checkpoints fit on disk, PI must
  be Faculty. They hold for every program that writes to the database, not only our app.
- **No schema changes in Phase 2** (`docs/SCHEMA_CHANGES.md`).

## 3. GUI tour; insert, search, update, delete (B, 2:00)

**Show:** click through the sidebar once: Catalog, GPU Booking, Reservations & Jobs, Groups & Users,
Inventory (admin), Queries & Reports. Every entity screen has the same layout: filters, a sortable
table, Add / Edit / Delete, a message line.

Then **Groups & Users → Users**:

| Step | Do | See |
|---|---|---|
| Insert | **Add**: NetID `demo101`, Full name `Demo Student`, Email `demo101@example.edu`, Role `PhD` → **Save** | Green "✓ User demo101 added." List: 72 rows |
| Search | Type `demo` in "NetID, name or email" → **Search** | 1 row |
| Update | Select it → **Edit** → Role `MS` → **Save** | "✓ User demo101 updated."; Role column shows MS |
| Delete | **Delete** → confirm | "✓ User demo101 deleted."; **Clear** → 71 rows |

- Say: dropdowns show names, not ids, so a foreign key can only point at a row that exists. Searches
  combine optional filters, for example GPUs that are free at the app's time, on UP nodes, of one type.

**Code if asked:** `ui/screens/UsersPanel.java` (columns, filters, form) → `dao/UserDao.java` (the SQL)
→ `dao/Dao.java` (`prepare`: the only place a `PreparedStatement` is created).

## 4. Integrity and error handling (B, 1:00)

Still on **Users**:

1. **Add** with NetID `Bad NetID` → **Save**. Yellow "Please check your input": "NetID must be 3-20
   lowercase letters or digits, starting with a letter." The GUI caught it; nothing reached the database.
2. Change NetID to `dshah326` (exists), fill in a new email, **Save**. Red "Database error": "A user with
   that NetID already exists." The gray line under it is PostgreSQL's own message (`uq_user_netid`). The
   form stays open with what was typed. **Cancel**.
3. Search `dshah326`, select, **Delete** → confirm. "Can't delete: this record is still referenced by
   reservations." plus what to do instead: deactivate the user.

- Say: the GUI checks what it can (required fields, formats, ranges); the database is the final
  authority and checks everything again. `SqlErrors` is the one class that turns an SQLSTATE and
  constraint name into these messages; the full list of 83 tested cases is `docs/testing_checklist.md`.
- If there's time: the app also survives PostgreSQL being stopped (checklist D01–D05). Don't do it live.

## 5. Multi-table join and aggregate (A, 1:45)

**Show:** **Queries & Reports**.

1. **Q1 "Where can I run a model now?"** (default model `Llama-3.1-8B-Instruct : bf16`) → **Run**.
   3 rows: gpu-a100-03 (6 GPUs free), gpu-a6000-01 (4), gpu-a6000-02 (3).
   - Say: an **8-table join**: model version → staged copies → nodes (UP) → GPUs → GPU types, plus
     verified environments whose CUDA version the node supports, plus current bookings to count free GPUs.
   - Click **Show SQL**: the app runs the exact file `sql/queries/Q1.sql`, which also runs in psql.
     Its parameters (`:'now'`, model, version) become `?` in a `PreparedStatement`.
2. **Q2 "Quota usage this week"** → **Run**. 6 rows; Computational Genomics Lab has used 86.3 % of its
   300 GPU-hours.
   - Say: **aggregate** (SUM of GPU count × hours, COUNT of reservations and users) over an **outer join**,
     so a group with no bookings still appears with 0. Weeks start on Monday, like the quota trigger.
- The other six: Q3 correlated NOT EXISTS, Q4 relational division, Q5 window function RANK, Q6 CTE with
  HAVING, Q7 conditional aggregates, Q8 time-slot search.

## 6. Booking transaction and rollback (B, 2:30)

**Show:** **GPU Booking → Book GPUs**, and the Terminal with the count command. (Same steps as
`docs/booking_demo.md`.)

1. **Count first** in the Terminal: **2367 / 5157**. The screen shows the same numbers at the bottom.
2. **Successful booking.** User `tkumar819 - Tomas Kumar` (group Smart Mobility Lab fills in), Start
   `2026-11-03 10:00`, End `2026-11-03 14:00`, Node `gpu-a100-02`, Purpose `Demo 1` →
   **Check availability** → tick GPU **25** and **26** → **Book selected GPUs**.
   - See: "✓ Reservation N booked: GPU 25, GPU 26." Rows **2368 / 5159** (one reservation, two GPU
     rows); quota line 385.0 → 393.0 of 600.0.
3. **Failed booking.** Same form, Purpose `Demo 2`. GPUs 25 and 26 now show Booked. Make sure only GPU
   **27** (Free) and GPU **30** (Booked) are ticked → **Book selected GPUs**.
   - See: "GPU 30 is already booked during that time." and "The whole booking was rolled back, so nothing
     was saved."
   - Run the count again: still **2368 / 5159**. GPU 27 still shows **Free**.
- Say: it is **one transaction**: `setAutoCommit(false)` → insert the reservation (`RETURNING id`) →
  one `reservation_gpu` row per GPU → `commit()`. GPU 27's row *was* inserted; the trigger refused GPU 30
  (GH001), and `rollback()` undid both. The "at least one GPU" rule (GH004) is **deferred**, so it is
  checked by `commit()`, which is why `commit()` sits inside the same `try`.
- Say: before inserting, we lock the chosen GPU rows in id order, so two people booking the same GPU at
  the same moment don't deadlock; the second one gets GH001. `BookingTestMain` tries 8 at once: 1 wins.

**Code if asked:** `db/Transactions.java` (commit / rollback), `service/BookingService.java` (`book`,
`lockGpus`), `check_reservation` in `sql/01_schema.sql` (the trigger).

## 7. Slot finder (A, 1:30)

**Show:** **GPU Booking → Slot finder**.

1. Model version `Llama-3.1-70B-Instruct : bf16`, Hours `6`, Days `7` → **Find slots**.
   - See: 6 options. The first is gpu-a100-02, 2026-11-02 10:00–16:00, **GPU 25, GPU 26**: the 70B model
     needs 160 GB, so two 80 GB GPUs on one node.
2. With the first row selected → **Book this slot** → User `tkumar819` (group fills in), purpose
   prefilled → **Save**. See: "… booked: GPU 25, GPU 26 on gpu-a100-02."
3. **Book this slot** again with the same row → **Save**. See: "GPU 25 is already booked during that
   time." The list was out of date, and the database refused the double booking.
- Say: it combines five conditions from ten tables: checkpoint staged on the node, environment verified,
  node CUDA new enough, enough GPUs of enough memory, all free for the whole duration.
- Say: **the key idea**: the earliest slot starts either now or exactly when a booking of one of its
  GPUs ends. So it tries 12 to 19 start times per node instead of every hour (168), and finds slots that
  start at, say, 10:30. Booking uses the same transaction as segment 6, so every rule still applies.
- 7 ms on the small data, 60 ms on the large data (Q8, which tries every hour, takes 532 ms).

**Code if asked:** `sql/queries/slot_finder.sql`, `service/SlotFinder.java`, `docs/advanced_feature.md`.

## 8. Indexing results (B, 1:45)

**Show:** the Summary table in `docs/indexing_results.md`.

- Setup: `gpuhub_large`, about 96k reservations, 259k jobs. Every query ran with and without its index,
  median of 5 runs. Each index was dropped inside a transaction that was rolled back, so the schema never
  changed.
- **Biggest win:** Q6 (booked but idle) with `idx_job_reservation`: **49 seconds → 11 ms**, about
  4,400×. Q6 adds up the jobs of each of 2,215 recent reservations with a correlated subquery.
  PostgreSQL does not index foreign keys by itself, so without this index every one of those subqueries
  reads all 259k jobs (16 ms each); with it, 0.001 ms each.
  - Live (optional): run the prepared Q6 command in the second Terminal tab. About 20 ms in psql,
    10 rows. Don't run it without the index: it takes almost a minute.
- **GiST for overlap:** the double-booking check uses `tsrange && tsrange`. Only a GiST index
  (`idx_res_period`) can answer that; 19× faster, and 8× for the slot finder.
- **Column order matters:** `idx_res_group_start (group_id, start_time)` makes the quota trigger 20×
  faster for *one* group, but doesn't help Q2, which wants *every* group's week.
- **The planner can be wrong:** it doesn't use the GiST index for Q8 because it can't estimate the
  condition, and with default cost settings `idx_job_submit` makes Q7 slower.
- Conclusion: we kept all Phase 1 indexes.

## 9. Wrap-up (A, 0:30)

- Recap: 15 tables in BCNF, rules enforced in the database, every statement a `PreparedStatement`,
  transactions that roll back as a whole, a slot finder, and indexes measured on 259k jobs.
- Tested: 46 constraint tests, 127 automated application tests, 83 checklist cases.
- Invite questions.

---

## After a rehearsal

Reset the data (step 1 of "Before the demo"), or remove just the demo rows:

```bash
psql -d gpuhub -c "SET search_path TO gpuhub" -c "DELETE FROM reservation WHERE purpose LIKE 'Demo%' OR purpose LIKE 'Run Llama%'"
```

---

## Likely instructor questions

**1. What normal form is your schema in, and how do you know?**
BCNF. In every table, the only non-trivial functional dependencies come from keys (the primary key or a
UNIQUE candidate key such as `net_id` or `(node_id, slot_index)`). We avoided the usual sources of
redundancy: `job` stores `reservation_id` but not the user or group; `gpu` stores `gpu_type_id` but not
the type's VRAM; GPU-hours and storage used are computed, never stored.

**2. Why use triggers instead of CHECK constraints or Java code?**
A CHECK constraint only sees one row. Our rules compare a row with other rows: overlapping bookings,
the week's total hours, the node's total checkpoint size. In the database they hold for every client
(psql, the loader, our app), and the trigger locks the rows it reads, so two concurrent bookings can't
both slip through.

**3. What is a deferred constraint, and where do you use one?**
It is checked at COMMIT instead of after each statement. We need it twice: a new group references its PI's
membership, but the membership references the group, so neither can be inserted first. And a new
reservation has no GPU until its `reservation_gpu` rows follow. Both are `DEFERRABLE INITIALLY DEFERRED`.
That is why `commit()` is inside the same `try` as the inserts: it can be the statement that fails.

**4. Why did you create each index?**
PostgreSQL indexes primary keys and UNIQUE constraints automatically, but not foreign keys. So we indexed
the foreign keys our joins follow: `job (reservation_id)` (Q6, 4,400×), `reservation_gpu (gpu_id)` (GPU →
its bookings in the double-booking check), `job (env_id)`, `membership (group_id)`, `gpu (gpu_type_id)`,
`ai_model (maintainer_id)`, and the three `(model_id, version_tag)` indexes. Then the booking rules:
GiST on `tsrange(start_time, end_time)` for overlap (19×), and `reservation (group_id, start_time)` for
one group's weekly quota (20×). `job (submit_time)` is for the time-range reports Q3 and Q7.

**5. How do you prevent SQL injection?**
Every statement is a `PreparedStatement`, created in one place (`Dao.prepare`), and every value is bound
with `setObject`, so user input is never part of the SQL text. Optional search filters only add
conditions written in our code. The report files' psql variables become `?`. We escape `%` and `_` in
search text so they match literally. Searching users for `' OR '1'='1` returns 0 rows.

**6. What happens if two users book the same GPU at the same moment?**
The booking locks the chosen GPU rows (`SELECT … FOR UPDATE`) in id order. The second transaction waits
until the first commits, then the trigger sees the first booking and raises GH001. Locking in a fixed
order prevents a deadlock. `BookingTestMain` starts 8 identical bookings at once: 1 succeeds and 7 get GH001.

**7. Why is ModelVersion a weak entity, and why does Books use an aggregation?**
A checkpoint has no identity without its model: "bf16" alone means nothing, so its key is
(model_id, version_tag). Books attaches to the MemberOf relationship because a booking is made *as a
member of a group*. That turns "only book for your own group" into the foreign key
`reservation (user_id, group_id) → membership`.

**8. Why does a reservation need a deferred check but a job doesn't?**
A job is a single row checked against its existing reservation (GH005), so it can be checked
immediately. A reservation's rule is about rows that are inserted after it (its GPUs), so it can only be
checked once the transaction is complete.

**9. What happens if the database goes down while the app is running?**
Each action opens its own connection, so nothing goes stale. The status bar turns red within about 10
seconds, every action shows "Can't reach the database — check config/db.properties and that PostgreSQL
is running", and the window keeps working. A transaction cut off before COMMIT is rolled back by
PostgreSQL. When the server is back, the app reconnects by itself (tested by stopping PostgreSQL with the
app open).

**10. Why didn't Q2 use `idx_res_group_start`, and what would you change?**
The B-tree is sorted by `group_id` first. Q2 has no condition on `group_id`, so this week's rows are
spread over the whole index, and a parallel table scan is cheaper. An index starting with `start_time`
made Q2 about 5× faster in a what-if test. We didn't add it, because Q2 already takes 6 ms on the large
data and every index slows down inserts.
