-- =====================================================================
--  GPU Cluster Hub -- terminal demo: the database refusing bad data
--
--  Each case runs in its own transaction and is rolled back (or fails at
--  COMMIT), so the data is unchanged afterwards. Run from the repo root:
--
--      psql -d gpuhub -f tests/demo_cases.sql          # all cases
--
--  or open psql and copy one case at a time:  psql -d gpuhub
--  With VERBOSITY verbose, every error line starts with its SQLSTATE
--  (23505, GH001, ...), the same codes the app turns into messages.
-- =====================================================================

SET search_path TO gpuhub;
\set VERBOSITY verbose
\set ON_ERROR_STOP off

\echo
\echo '=== 1. Duplicate: a user with a NetID that exists (23505, UNIQUE) ==='
BEGIN;
INSERT INTO cluster_user (net_id, full_name, email, user_role)
VALUES ('dshah326', 'Someone Else', 'someone@example.edu', 'PhD');
ROLLBACK;

\echo
\echo '=== 2. Invalid value: NetID with capitals and a space (23514, CHECK ck_user_netid) ==='
BEGIN;
INSERT INTO cluster_user (net_id, full_name, email, user_role)
VALUES ('Bad NetID', 'Someone Else', 'someone@example.edu', 'PhD');
ROLLBACK;

\echo
\echo '=== 3. Missing reference: a GPU in node 999 that does not exist (23503, FOREIGN KEY) ==='
BEGIN;
INSERT INTO gpu (node_id, slot_index, gpu_type_id, serial_number, installed_on)
VALUES (999, 0, 1, 'DEMO-0001', '2026-01-01');
ROLLBACK;

\echo
\echo '=== 4. Delete a referenced record: user dshah326 has 73 reservations (23503, ON DELETE RESTRICT) ==='
BEGIN;
DELETE FROM cluster_user WHERE net_id = 'dshah326';
ROLLBACK;

\echo
\echo '=== 5. Book for a group you are not in: myamamot092 for Smart Mobility Lab (23503, FK to membership) ==='
BEGIN;
INSERT INTO reservation (user_id, group_id, start_time, end_time, purpose, res_status, created_at)
SELECT u.user_id, g.group_id, '2026-11-03 10:00', '2026-11-03 14:00', 'demo', 'CONFIRMED', '2026-11-02 09:00'
  FROM cluster_user u, research_group g
 WHERE u.net_id = 'myamamot092' AND g.group_name = 'Smart Mobility Lab';
ROLLBACK;

\echo
\echo '=== 6. Reservation longer than 72 hours (23514, CHECK ck_res_maxlen) ==='
BEGIN;
INSERT INTO reservation (user_id, group_id, start_time, end_time, purpose, res_status, created_at)
SELECT u.user_id, g.group_id, '2026-11-03 10:00', '2026-11-06 11:00', 'demo', 'CONFIRMED', '2026-11-02 09:00'
  FROM cluster_user u, research_group g
 WHERE u.net_id = 'tkumar819' AND g.group_name = 'Smart Mobility Lab';
ROLLBACK;

\echo
\echo '=== 7. Double booking: GPU 30 is already booked 2026-11-03 10:00-14:00 (GH001, trigger) ==='
BEGIN;
INSERT INTO reservation (user_id, group_id, start_time, end_time, purpose, res_status, created_at)
SELECT u.user_id, g.group_id, '2026-11-03 10:00', '2026-11-03 14:00', 'demo', 'CONFIRMED', '2026-11-02 09:00'
  FROM cluster_user u, research_group g
 WHERE u.net_id = 'tkumar819' AND g.group_name = 'Smart Mobility Lab';
INSERT INTO reservation_gpu VALUES (currval(pg_get_serial_sequence('reservation', 'reservation_id')), 30);
ROLLBACK;

\echo
\echo '=== 8. GPU on a node in DRAIN: GPU 61 on gpu-v100-01 (GH002, trigger) ==='
BEGIN;
INSERT INTO reservation (user_id, group_id, start_time, end_time, purpose, res_status, created_at)
SELECT u.user_id, g.group_id, '2026-11-03 10:00', '2026-11-03 14:00', 'demo', 'CONFIRMED', '2026-11-02 09:00'
  FROM cluster_user u, research_group g
 WHERE u.net_id = 'tkumar819' AND g.group_name = 'Smart Mobility Lab';
INSERT INTO reservation_gpu VALUES (currval(pg_get_serial_sequence('reservation', 'reservation_id')), 61);
ROLLBACK;

\echo
\echo '=== 9. Weekly quota: 6 GPUs x 8 h for Computational Genomics Lab (259 of 300 used) (GH003, trigger) ==='
BEGIN;
INSERT INTO reservation (user_id, group_id, start_time, end_time, purpose, res_status, created_at)
SELECT u.user_id, g.group_id, '2026-11-03 10:00', '2026-11-03 18:00', 'demo', 'CONFIRMED', '2026-11-02 09:00'
  FROM cluster_user u, research_group g
 WHERE u.net_id = 'lsingh187' AND g.group_name = 'Computational Genomics Lab';
INSERT INTO reservation_gpu
SELECT currval(pg_get_serial_sequence('reservation', 'reservation_id')), gpu_id
  FROM generate_series(17, 22) AS gpu_id;
ROLLBACK;

\echo
\echo '=== 10. Reservation without a GPU: the INSERT works, COMMIT fails (GH004, deferred) ==='
BEGIN;
INSERT INTO reservation (user_id, group_id, start_time, end_time, purpose, res_status, created_at)
SELECT u.user_id, g.group_id, '2026-11-03 10:00', '2026-11-03 14:00', 'demo', 'CONFIRMED', '2026-11-02 09:00'
  FROM cluster_user u, research_group g
 WHERE u.net_id = 'tkumar819' AND g.group_name = 'Smart Mobility Lab';
COMMIT;

\echo
\echo '=== 11. Group whose PI is not a member: the INSERT works, COMMIT fails (23503, deferred FK) ==='
BEGIN;
INSERT INTO research_group (group_name, department, pi_user_id, weekly_gpu_hour_quota)
SELECT 'Demo Lab', 'CSE', user_id, 100 FROM cluster_user WHERE net_id = 'ngarcia386';
COMMIT;

\echo
\echo '=== 12. The same group WITH its PI membership in one transaction: the deferred check passes (rolled back) ==='
BEGIN;
INSERT INTO research_group (group_name, department, pi_user_id, weekly_gpu_hour_quota)
SELECT 'Demo Lab', 'CSE', user_id, 100 FROM cluster_user WHERE net_id = 'ngarcia386';
INSERT INTO membership (user_id, group_id, member_role)
SELECT user_id, currval(pg_get_serial_sequence('research_group', 'group_id')), 'Manager'
  FROM cluster_user WHERE net_id = 'ngarcia386';
SET CONSTRAINTS ALL IMMEDIATE;     -- checks the deferred rules now, like COMMIT would
SELECT 'deferred checks passed' AS result;
ROLLBACK;

\echo
\echo '=== 13. Job that starts after its reservation ends: reservation 2023 is 16:00-19:00 (GH005, trigger) ==='
BEGIN;
INSERT INTO job (reservation_id, env_id, job_name, submit_time, start_time, job_state)
SELECT 2023, env_id, 'demo-job', '2026-11-02 16:00', '2026-11-02 20:00', 'RUNNING'
  FROM software_env WHERE env_name = 'torch2.4-cu124-py311';
ROLLBACK;

\echo
\echo '=== 14. A PyTorch job loads a JAX checkpoint not verified for its environment (GH006, trigger) ==='
BEGIN;
INSERT INTO job (reservation_id, env_id, job_name, submit_time, job_state)
SELECT 2023, env_id, 'demo-job', '2026-11-02 16:00', 'QUEUED'
  FROM software_env WHERE env_name = 'torch2.4-cu124-py311';
INSERT INTO job_loads_version (job_id, model_id, version_tag, usage_role)
SELECT currval(pg_get_serial_sequence('job', 'job_id')), model_id, 'jax-bf16', 'inference'
  FROM ai_model WHERE model_name = 'gemma-2-9b-it';
ROLLBACK;

\echo
\echo '=== 15. Shrink a node disk below what is staged on it: gpu-a100-01 holds 42.64 GB (GH007, trigger) ==='
BEGIN;
UPDATE compute_node SET local_nvme_tb = 0.01 WHERE hostname = 'gpu-a100-01';
ROLLBACK;

\echo
\echo '=== 16. Change a PI to PhD: ngarcia386 leads Video Understanding Lab (GH008, trigger) ==='
BEGIN;
UPDATE cluster_user SET user_role = 'PhD' WHERE net_id = 'ngarcia386';
ROLLBACK;

\echo
\echo '=== Nothing was changed: row counts are the same as after loading ==='
SELECT (SELECT COUNT(*) FROM cluster_user)    AS users,
       (SELECT COUNT(*) FROM research_group)  AS groups,
       (SELECT COUNT(*) FROM reservation)     AS reservations,
       (SELECT COUNT(*) FROM reservation_gpu) AS reservation_gpus,
       (SELECT COUNT(*) FROM job)             AS jobs;
