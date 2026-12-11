-- =====================================================================
--  GPU Cluster Hub -- terminal demo
--    Part 1 (cases 1-16):   the database refusing bad data
--    Part 2 (cases 1S-16S): the same rules accepting valid data
--
--  psql -d gpuhub -f tests/demo_cases.sql     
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
SET CONSTRAINTS ALL IMMEDIATE;     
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
\echo '=== 1S. New user with a NetID nobody has: accepted ==='
BEGIN;
INSERT INTO cluster_user (net_id, full_name, email, user_role)
VALUES ('demo001', 'Demo Student', 'demo001@example.edu', 'PhD')
RETURNING user_id, net_id, full_name, user_role, is_active;
ROLLBACK;

\echo
\echo '=== 2S. NetIDs at both length limits of ck_user_netid (3 and 20 characters): accepted ==='
BEGIN;
INSERT INTO cluster_user (net_id, full_name, email, user_role)
VALUES ('abc',                  'Short NetID', 'abc@example.edu',  'MS'),
       ('a234567890123456789z', 'Long NetID',  'long@example.edu', 'MS')
RETURNING net_id, length(net_id) AS chars;
ROLLBACK;

\echo
\echo '=== 3S. New GPU in the free slot 4 of gpu-a100p-01 (slots 0-3 are used): accepted ==='
BEGIN;
INSERT INTO gpu (node_id, slot_index, gpu_type_id, serial_number, installed_on)
SELECT n.node_id, 4, t.gpu_type_id, 'DEMO-0001', '2026-11-02'
  FROM compute_node n, gpu_type t
 WHERE n.hostname = 'gpu-a100p-01' AND t.type_name = 'A100-PCIE-40GB'
RETURNING gpu_id, node_id, slot_index, gpu_status;
SELECT gpu_id, hostname, slot_index, type_name, gpu_status
  FROM v_gpu_inventory WHERE hostname = 'gpu-a100p-01' ORDER BY slot_index;
ROLLBACK;

\echo
\echo '=== 4S. Delete reservation 2024 (no jobs): its 4 GPU rows go with it (ON DELETE CASCADE) ==='
BEGIN;
SELECT COUNT(*) AS gpu_rows_before FROM reservation_gpu WHERE reservation_id = 2024;
DELETE FROM reservation WHERE reservation_id = 2024;
SELECT COUNT(*) AS gpu_rows_after  FROM reservation_gpu WHERE reservation_id = 2024;
SET CONSTRAINTS ALL IMMEDIATE;
ROLLBACK;

\echo
\echo '=== 5S. myamamot092 books GPU 27 for their OWN group, Robot Perception Lab: accepted ==='
\echo '        (GPU 27 has a CANCELLED booking at 13:00-15:00; cancelled bookings do not block)'
BEGIN;
INSERT INTO reservation (user_id, group_id, start_time, end_time, purpose, res_status, created_at)
SELECT u.user_id, g.group_id, '2026-11-03 10:00', '2026-11-03 14:00', 'demo', 'CONFIRMED', '2026-11-02 09:00'
  FROM cluster_user u, research_group g
 WHERE u.net_id = 'myamamot092' AND g.group_name = 'Robot Perception Lab';
INSERT INTO reservation_gpu VALUES (currval(pg_get_serial_sequence('reservation', 'reservation_id')), 27);
SET CONSTRAINTS ALL IMMEDIATE;
SELECT reservation_id, start_time, end_time, gpu_count, gpu_hours
  FROM v_reservation_hours
 WHERE reservation_id = currval(pg_get_serial_sequence('reservation', 'reservation_id'));
ROLLBACK;

\echo
\echo '=== 6S. Reservation of exactly 72 hours on GPU 11 (the limit is <= 72 h): accepted ==='
BEGIN;
INSERT INTO reservation (user_id, group_id, start_time, end_time, purpose, res_status, created_at)
SELECT u.user_id, g.group_id, '2026-11-03 10:00', '2026-11-06 10:00', 'demo', 'CONFIRMED', '2026-11-02 09:00'
  FROM cluster_user u, research_group g
 WHERE u.net_id = 'tkumar819' AND g.group_name = 'Smart Mobility Lab';
INSERT INTO reservation_gpu VALUES (currval(pg_get_serial_sequence('reservation', 'reservation_id')), 11);
SET CONSTRAINTS ALL IMMEDIATE;
SELECT reservation_id, end_time - start_time AS length, gpu_hours
  FROM v_reservation_hours
 WHERE reservation_id = currval(pg_get_serial_sequence('reservation', 'reservation_id'));
ROLLBACK;

\echo
\echo '=== 7S. GPU 30 at 17:00-21:00, starting the minute its 13:00-17:00 booking ends: accepted ==='
\echo '        (time ranges are [start, end), so back-to-back bookings do not overlap)'
BEGIN;
INSERT INTO reservation (user_id, group_id, start_time, end_time, purpose, res_status, created_at)
SELECT u.user_id, g.group_id, '2026-11-03 17:00', '2026-11-03 21:00', 'demo', 'CONFIRMED', '2026-11-02 09:00'
  FROM cluster_user u, research_group g
 WHERE u.net_id = 'tkumar819' AND g.group_name = 'Smart Mobility Lab';
INSERT INTO reservation_gpu VALUES (currval(pg_get_serial_sequence('reservation', 'reservation_id')), 30);
SET CONSTRAINTS ALL IMMEDIATE;
SELECT r.reservation_id, r.start_time, r.end_time, r.res_status
  FROM reservation r JOIN reservation_gpu rg USING (reservation_id)
 WHERE rg.gpu_id = 30 AND r.start_time::date = '2026-11-03'
 ORDER BY r.start_time;
ROLLBACK;

\echo
\echo '=== 8S. Put gpu-v100-01 back to UP, then GPU 61 can be booked: accepted ==='
BEGIN;
UPDATE compute_node SET node_status = 'UP' WHERE hostname = 'gpu-v100-01';
INSERT INTO reservation (user_id, group_id, start_time, end_time, purpose, res_status, created_at)
SELECT u.user_id, g.group_id, '2026-11-03 10:00', '2026-11-03 14:00', 'demo', 'CONFIRMED', '2026-11-02 09:00'
  FROM cluster_user u, research_group g
 WHERE u.net_id = 'tkumar819' AND g.group_name = 'Smart Mobility Lab';
INSERT INTO reservation_gpu VALUES (currval(pg_get_serial_sequence('reservation', 'reservation_id')), 61);
SET CONSTRAINTS ALL IMMEDIATE;
SELECT gpu_id, hostname, node_status, gpu_status FROM v_gpu_inventory WHERE gpu_id = 61;
ROLLBACK;

\echo
\echo '=== 9S. Same booking as case 9 with 5 GPUs instead of 6: 259 + 5 x 8 = 299 of 300 hours, accepted ==='
BEGIN;
INSERT INTO reservation (user_id, group_id, start_time, end_time, purpose, res_status, created_at)
SELECT u.user_id, g.group_id, '2026-11-03 10:00', '2026-11-03 18:00', 'demo', 'CONFIRMED', '2026-11-02 09:00'
  FROM cluster_user u, research_group g
 WHERE u.net_id = 'lsingh187' AND g.group_name = 'Computational Genomics Lab';
INSERT INTO reservation_gpu
SELECT currval(pg_get_serial_sequence('reservation', 'reservation_id')), gpu_id
  FROM generate_series(17, 21) AS gpu_id;
SET CONSTRAINTS ALL IMMEDIATE;
SELECT g.group_name, ROUND(SUM(h.gpu_hours), 1) AS used_this_week, g.weekly_gpu_hour_quota AS quota
  FROM v_reservation_hours h JOIN research_group g USING (group_id)
 WHERE g.group_name = 'Computational Genomics Lab' AND h.res_status <> 'CANCELLED'
   AND h.start_time >= '2026-11-02' AND h.start_time < '2026-11-09'
 GROUP BY g.group_name, g.weekly_gpu_hour_quota;
ROLLBACK;

\echo
\echo '=== 10S. Same reservation as case 10, now with one GPU: the deferred GH004 check passes ==='
BEGIN;
INSERT INTO reservation (user_id, group_id, start_time, end_time, purpose, res_status, created_at)
SELECT u.user_id, g.group_id, '2026-11-03 10:00', '2026-11-03 14:00', 'demo', 'CONFIRMED', '2026-11-02 09:00'
  FROM cluster_user u, research_group g
 WHERE u.net_id = 'tkumar819' AND g.group_name = 'Smart Mobility Lab';
INSERT INTO reservation_gpu VALUES (currval(pg_get_serial_sequence('reservation', 'reservation_id')), 27);
SET CONSTRAINTS ALL IMMEDIATE;
SELECT 'deferred checks passed' AS result;
ROLLBACK;

\echo
\echo '=== 11S. Hand Computational Genomics Lab to ecohen656 (Faculty, already a member): accepted ==='
BEGIN;
UPDATE research_group
   SET pi_user_id = (SELECT user_id FROM cluster_user WHERE net_id = 'ecohen656')
 WHERE group_name = 'Computational Genomics Lab';
SET CONSTRAINTS ALL IMMEDIATE;
SELECT g.group_name, u.net_id AS new_pi, u.user_role, m.member_role
  FROM research_group g
  JOIN cluster_user u ON u.user_id = g.pi_user_id
  JOIN membership m   ON m.user_id = g.pi_user_id AND m.group_id = g.group_id
 WHERE g.group_name = 'Computational Genomics Lab';
ROLLBACK;

\echo
\echo '=== 12S. End to end: new group + PI + a student member, and the student books for it ==='
BEGIN;
INSERT INTO research_group (group_name, department, pi_user_id, weekly_gpu_hour_quota)
SELECT 'Demo Lab', 'CSE', user_id, 100 FROM cluster_user WHERE net_id = 'irossi877';
INSERT INTO membership (user_id, group_id, member_role)
SELECT user_id, currval(pg_get_serial_sequence('research_group', 'group_id')), 'Manager'
  FROM cluster_user WHERE net_id = 'irossi877';
INSERT INTO membership (user_id, group_id, member_role)
SELECT user_id, currval(pg_get_serial_sequence('research_group', 'group_id')), 'Member'
  FROM cluster_user WHERE net_id = 'tkumar819';
INSERT INTO reservation (user_id, group_id, start_time, end_time, purpose, res_status, created_at)
SELECT u.user_id, currval(pg_get_serial_sequence('research_group', 'group_id')),
       '2026-11-03 10:00', '2026-11-03 14:00', 'demo', 'CONFIRMED', '2026-11-02 09:00'
  FROM cluster_user u WHERE u.net_id = 'tkumar819';
INSERT INTO reservation_gpu VALUES (currval(pg_get_serial_sequence('reservation', 'reservation_id')), 27);
SET CONSTRAINTS ALL IMMEDIATE;
SELECT g.group_name, u.net_id, m.member_role
  FROM research_group g JOIN membership m USING (group_id) JOIN cluster_user u USING (user_id)
 WHERE g.group_name = 'Demo Lab' ORDER BY m.member_role;
ROLLBACK;

\echo
\echo '=== 13S. Job inside reservation 2023 (16:00-19:00), ending exactly at 19:00: accepted ==='
BEGIN;
INSERT INTO job (reservation_id, env_id, job_name, submit_time, start_time, end_time,
                 job_state, exit_code, peak_vram_gb, avg_gpu_util_pct)
SELECT 2023, env_id, 'demo-job', '2026-11-02 16:00', '2026-11-02 16:05', '2026-11-02 19:00',
       'COMPLETED', 0, 30.5, 81.0
  FROM software_env WHERE env_name = 'torch2.4-cu124-py311'
RETURNING job_id, job_name, start_time, end_time, job_state, exit_code;
ROLLBACK;

\echo
\echo '=== 14S. A PyTorch job loads two Llama-3.1-8B checkpoints verified for its environment: accepted ==='
BEGIN;
INSERT INTO job (reservation_id, env_id, job_name, submit_time, job_state)
SELECT 2023, env_id, 'demo-job', '2026-11-02 16:00', 'QUEUED'
  FROM software_env WHERE env_name = 'torch2.4-cu124-py311';
INSERT INTO job_loads_version (job_id, model_id, version_tag, usage_role)
SELECT currval(pg_get_serial_sequence('job', 'job_id')), model_id, v.tag, v.role
  FROM ai_model, (VALUES ('bf16', 'fine-tune'), ('awq-int4', 'evaluation')) AS v(tag, role)
 WHERE model_name = 'Llama-3.1-8B-Instruct';
SELECT j.job_id, m.model_name, jl.version_tag, jl.usage_role, e.env_name
  FROM job_loads_version jl
  JOIN job j          USING (job_id)
  JOIN ai_model m     USING (model_id)
  JOIN software_env e ON e.env_id = j.env_id
 WHERE jl.job_id = currval(pg_get_serial_sequence('job', 'job_id'));
ROLLBACK;

\echo
\echo '=== 15S. Shrink gpu-a100-01 to 0.05 TB = 50 GB, still above the 42.64 GB staged: accepted ==='
BEGIN;
UPDATE compute_node SET local_nvme_tb = 0.05 WHERE hostname = 'gpu-a100-01';
SELECT n.hostname, n.local_nvme_tb * 1000 AS capacity_gb, SUM(mv.checkpoint_size_gb) AS staged_gb
  FROM compute_node n
  JOIN node_hosts_version h USING (node_id)
  JOIN model_version mv     USING (model_id, version_tag)
 WHERE n.hostname = 'gpu-a100-01'
 GROUP BY n.hostname, n.local_nvme_tb;
ROLLBACK;

\echo
\echo '=== 15S-b. Stage Llama-3.1-8B bf16 (16.1 GB) on gpu-a100-01 at its real 7.68 TB size: accepted ==='
BEGIN;
INSERT INTO node_hosts_version (node_id, model_id, version_tag, local_path, staged_on)
SELECT n.node_id, m.model_id, 'bf16', '/scratch/models/llama-3_1-8b-instruct/bf16', '2026-11-02'
  FROM compute_node n, ai_model m
 WHERE n.hostname = 'gpu-a100-01' AND m.model_name = 'Llama-3.1-8B-Instruct'
RETURNING node_id, model_id, version_tag, local_path;
ROLLBACK;

\echo
\echo '=== 16S. Change irossi877 (Faculty, NOT a PI) to Postdoc: accepted ==='
BEGIN;
UPDATE cluster_user SET user_role = 'Postdoc' WHERE net_id = 'irossi877'
RETURNING net_id, full_name, user_role;
ROLLBACK;

\echo
\echo '=== Nothing was changed: row counts are the same as after loading ==='
SELECT (SELECT COUNT(*) FROM cluster_user)    AS users,
       (SELECT COUNT(*) FROM research_group)  AS groups,
       (SELECT COUNT(*) FROM reservation)     AS reservations,
       (SELECT COUNT(*) FROM reservation_gpu) AS reservation_gpus,
       (SELECT COUNT(*) FROM job)             AS jobs;
