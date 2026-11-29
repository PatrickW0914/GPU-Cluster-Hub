# Schema changes

Changes to `sql/01_schema.sql` after the Phase 1 submission. The course asks for every change to be
recorded here (what, why, date).

| Date | What | Why |
|---|---|---|
| — | **None.** | Phase 2 needed no schema change. |

`sql/01_schema.sql`, `tests/constraint_tests.sql` and `data/` are byte-for-byte the same as in the
Phase 1 baseline commit (`e98458f`); check with:

```bash
git diff --stat e98458f HEAD -- sql/01_schema.sql tests/constraint_tests.sql data/   # prints nothing
```

Things we considered and did **not** change (details in `docs/final_report.md`, section 2.5, and
`docs/indexing_results.md`):

- No new indexes: the experiments on `gpuhub_large` showed the Phase 1 indexes are the useful ones.
  An index on `reservation (start_time)` would help Q2 if the cluster grew.
- Rules the database does not check, which the application checks instead: a reservation's times
  are edited while it has jobs (GH005 is only checked when a job changes); a cancelled reservation's
  unfinished jobs are cancelled with it; only active users can book.

`sql/schema.sql` (from Phase 1) holds only the 15 `CREATE TABLE` statements, identical to those in
`sql/01_schema.sql`, without the schema setup, triggers, views and indexes. Nothing uses it; always
build the database from `sql/01_schema.sql`.
