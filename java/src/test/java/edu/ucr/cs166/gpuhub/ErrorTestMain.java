package edu.ucr.cs166.gpuhub;

import edu.ucr.cs166.gpuhub.dao.CompatibilityDao;
import edu.ucr.cs166.gpuhub.dao.EnvDao;
import edu.ucr.cs166.gpuhub.dao.GpuDao;
import edu.ucr.cs166.gpuhub.dao.GpuTypeDao;
import edu.ucr.cs166.gpuhub.dao.GroupDao;
import edu.ucr.cs166.gpuhub.dao.JobDao;
import edu.ucr.cs166.gpuhub.dao.JobLoadDao;
import edu.ucr.cs166.gpuhub.dao.ModelDao;
import edu.ucr.cs166.gpuhub.dao.ModelVersionDao;
import edu.ucr.cs166.gpuhub.dao.NodeDao;
import edu.ucr.cs166.gpuhub.dao.ReservationDao;
import edu.ucr.cs166.gpuhub.dao.StagedCopyDao;
import edu.ucr.cs166.gpuhub.dao.UserDao;
import edu.ucr.cs166.gpuhub.db.Database;
import edu.ucr.cs166.gpuhub.db.DbConfig;
import edu.ucr.cs166.gpuhub.db.SqlErrors;
import edu.ucr.cs166.gpuhub.db.Transactions;
import edu.ucr.cs166.gpuhub.entity.AiModel;
import edu.ucr.cs166.gpuhub.entity.ClusterUser;
import edu.ucr.cs166.gpuhub.entity.Compatibility;
import edu.ucr.cs166.gpuhub.entity.ComputeNode;
import edu.ucr.cs166.gpuhub.entity.Gpu;
import edu.ucr.cs166.gpuhub.entity.GpuType;
import edu.ucr.cs166.gpuhub.entity.Job;
import edu.ucr.cs166.gpuhub.entity.JobLoad;
import edu.ucr.cs166.gpuhub.entity.Membership;
import edu.ucr.cs166.gpuhub.entity.ModelVersion;
import edu.ucr.cs166.gpuhub.entity.ResearchGroup;
import edu.ucr.cs166.gpuhub.entity.Reservation;
import edu.ucr.cs166.gpuhub.entity.SoftwareEnv;
import edu.ucr.cs166.gpuhub.entity.StagedCopy;
import edu.ucr.cs166.gpuhub.service.BookingService;
import edu.ucr.cs166.gpuhub.service.GroupService;

import java.math.BigDecimal;
import java.sql.Connection;
import java.sql.DriverManager;
import java.sql.PreparedStatement;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.time.LocalDate;
import java.time.LocalDateTime;
import java.util.List;
import java.util.Map;

/**
 * Makes every kind of database error the app has to handle happen once, through the same DAO
 * and service code the screens use, and checks the friendly message from SqlErrors. Each case
 * runs in its own transaction that is always rolled back, so the data stays unchanged; the last
 * check compares the row count of every table. Run from java/ after "mvn -q package":
 *
 *   java -cp target/gpuhub.jar:target/test-classes edu.ucr.cs166.gpuhub.ErrorTestMain
 *
 * The case numbers (E01 ...) are the ones in docs/testing_checklist.md.
 */
public final class ErrorTestMain {

    private static final LocalDateTime NOW = LocalDateTime.of(2026, 11, 2, 9, 0); // the demo clock
    private static final LocalDateTime T10 = LocalDateTime.of(2027, 3, 1, 10, 0); // a Monday

    private static int passed = 0;
    private static int failed = 0;

    private ErrorTestMain() { }

    /** Test rows, created again inside each case's transaction. */
    private record Fixture(int piId, int phdId, int groupId, int nodeId, int gpuA, int gpuB,
                           int env1, int modelId) { }

    /** One case: it should fail with the given SQLSTATE. */
    private interface Case {
        void run(Connection c, Fixture f) throws SQLException;
    }

    public static void main(String[] args) throws SQLException {
        Map<String, Long> before = DaoTestMain.rowCounts();

        System.out.println("-- duplicates (23505)");
        refused("E01 user with a NetID that exists", "23505", "A user with that NetID already exists.",
                (c, f) -> new UserDao(c).insert(user("zzerr1", "Faculty")));
        refused("E02 group with a name that exists", "23505", "A research group with that name already exists.",
                (c, f) -> GroupService.create(c, group("ZZ Err Group", f.piId())));
        refused("E03 the same member twice", "23505", "That user is already a member of this group.",
                (c, f) -> new GroupDao(c).addMember(new Membership(f.piId(), f.groupId(), "Member", null)));
        refused("E04 two GPUs in one slot of a node", "23505", "That slot on the node already holds a GPU.",
                (c, f) -> new GpuDao(c).insert(gpu(f.nodeId(), 0, gpuTypeOf(c, f), "ZZERR-X", "AVAILABLE")));

        System.out.println("-- references to rows that don't exist (23503)");
        refused("E05 GPU on a node that doesn't exist", "23503", "Referenced record doesn't exist.",
                (c, f) -> new GpuDao(c).insert(gpu(999_999, 3, gpuTypeOf(c, f), "ZZERR-Y", "AVAILABLE")));
        refused("E06 booking for a group the user isn't in", "23503",
                "Referenced record doesn't exist: that user is not a member of that group.",
                (c, f) -> BookingService.book(c, reservation(f.phdId(), f.groupId(), 0, 4), List.of(f.gpuA())));
        refused("E07 job in a reservation that doesn't exist", "23503",
                "Referenced record doesn't exist: there is no reservation with that number.",
                (c, f) -> new JobDao(c).insert(queuedJob(999_999, f.env1())));
        refused("E08 group whose PI is not a member (checked at commit)", "23503",
                "Referenced record doesn't exist: the PI must be a member of the group.",
                (c, f) -> {
                    new GroupDao(c).insert(group("ZZ Err Group 2", f.piId())); // without the membership
                    checkDeferredRulesNow(c);
                });

        System.out.println("-- deleting rows that are still referenced (23503)");
        refused("E09 delete a node that has GPUs", "23503", "Can't delete: this record is still referenced by GPUs.",
                (c, f) -> new NodeDao(c).delete(f.nodeId()));
        refused("E10 delete a user who maintains a model", "23503",
                "Can't delete: this record is still referenced by models.",
                (c, f) -> new UserDao(c).delete(f.piId()));
        refused("E11 delete a reservation that has a job", "23503",
                "Can't delete: this record is still referenced by jobs.",
                (c, f) -> {
                    int resId = book(c, f, 0, 4, f.gpuA());
                    new JobDao(c).insert(queuedJob(resId, f.env1()));
                    new ReservationDao(c).delete(resId);
                });

        System.out.println("-- missing and invalid values (23502, 23514, 22001)");
        refused("E12 user without a full name", "23502", "Field full name is required.",
                (c, f) -> new UserDao(c).insert(new ClusterUser(0, "zzerr3", null, "zzerr3@example.edu", "PhD", false, true, null)));
        refused("E13 NetID with capitals and a space", "23514", SqlErrors.rule("ck_user_netid"),
                (c, f) -> new UserDao(c).insert(new ClusterUser(0, "Bad NetID", "Err Test", "zzerr4@example.edu", "PhD", false, true, null)));
        refused("E14 NetID longer than the column", "22001", "A value is too long for its field.",
                (c, f) -> new UserDao(c).insert(user("zz" + "x".repeat(30), "PhD")));
        refused("E15 reservation of 73 hours", "23514", "Reservations can't exceed 72 hours.",
                (c, f) -> book(c, f, 0, 73, f.gpuA()));
        refused("E16 reservation that ends before it starts", "23514", "A reservation must end after it starts.",
                (c, f) -> book(c, f, 4, 0, f.gpuA()));

        System.out.println("-- rules enforced by triggers (GH001-GH008)");
        refused("E17 GPU already booked at that time", "GH001", "GPU %d is already booked during that time.",
                (c, f) -> {
                    book(c, f, 0, 4, f.gpuA());
                    book(c, f, 2, 6, f.gpuA());
                });
        refused("E18 GPU in maintenance", "GH002", "That GPU is in maintenance/retired or its node isn't UP.",
                (c, f) -> book(c, f, 0, 4, f.gpuB()));
        refused("E19 over the weekly quota (11 h, quota 10 h)", "GH003",
                "This booking would exceed your group's weekly GPU-hour quota.",
                (c, f) -> book(c, f, 0, 11, f.gpuA()));
        refused("E20 reservation without a GPU (checked at commit)", "GH004", "Select at least one GPU.",
                (c, f) -> {
                    book(c, f, 0, 4);
                    checkDeferredRulesNow(c);
                });
        refused("E21 job that starts after its reservation ends", "GH005", "Job times must fall within the reservation.",
                (c, f) -> {
                    int resId = book(c, f, 0, 4, f.gpuA());
                    new JobDao(c).insert(new Job(0, resId, f.env1(), "zzerr-job", T10, T10.plusHours(5), null,
                            "RUNNING", null, null, null));
                });
        refused("E22 job loads a version not verified for its environment", "GH006",
                "That model version isn't verified for this environment.",
                (c, f) -> {
                    int resId = book(c, f, 0, 4, f.gpuA());
                    long jobId = new JobDao(c).insert(queuedJob(resId, f.env1()));
                    new JobLoadDao(c).insert(new JobLoad(jobId, f.modelId(), "v2", "inference"));
                });
        refused("E23 staging a checkpoint on a full node (60 + 60 GB > 100 GB)", "GH007",
                "Not enough NVMe space on that node.",
                (c, f) -> new StagedCopyDao(c).insert(new StagedCopy(f.nodeId(), f.modelId(), "v2", "/zzerr/v2", LocalDate.of(2026, 1, 1))));
        refused("E24 group whose PI is a PhD student", "GH008", "A group's PI must be a Faculty user.",
                (c, f) -> GroupService.create(c, group("ZZ Err Group 3", f.phdId())));

        System.out.println("-- connection problems");
        DbConfig config = loadConfig();
        connectionRefused("E25 PostgreSQL not running (nothing on the port)", "08001",
                "jdbc:postgresql://localhost:5999/gpuhub", config.user(), config.password());
        connectionRefused("E26 database that doesn't exist", "3D000",
                urlWithDatabase(config, "gpuhub_no_such_db"), config.user(), config.password());
        connectionRefused("E27 database user that doesn't exist", "28000",
                config.url(), "zz_no_such_role", "");
        tablesMissing(config);
        serverStoppedMidTransaction();

        check("row counts of all tables are unchanged", before.equals(DaoTestMain.rowCounts()));
        System.out.println(passed + " passed, " + failed + " failed");
        System.exit(failed == 0 ? 0 : 1);
    }

    // ------------------------------------------------------------------
    // Running a case
    // ------------------------------------------------------------------

    /** Thrown to roll back a case that did not fail as it should. */
    private static final String NO_ERROR = "no error";

    /**
     * Runs the case in a transaction and passes if it fails with that SQLSTATE and that friendly
     * message. A "%d" in the expected message stands for any number.
     */
    private static void refused(String name, String sqlState, String message, Case action) {
        String gotState;
        String gotMessage;
        try {
            Transactions.run(c -> {
                action.run(c, createFixture(c));
                // It should have failed by now. Fail on purpose, so that nothing is committed.
                throw new SQLException(NO_ERROR, NO_ERROR);
            });
            throw new IllegalStateException("unreachable");
        } catch (SQLException e) {
            gotState = e.getSQLState();
            gotMessage = SqlErrors.message(e);
        } catch (RuntimeException e) { // a mistake in the test itself
            gotState = "exception";
            gotMessage = e.toString();
        }
        boolean ok = sqlState.equals(gotState) && gotMessage.matches(toRegex(message));
        check(name + " -> " + gotState + ": " + gotMessage, ok);
    }

    /** Deferred rules are normally checked by commit(); this checks them inside the case's transaction. */
    private static void checkDeferredRulesNow(Connection c) throws SQLException {
        try (PreparedStatement ps = c.prepareStatement("SET CONSTRAINTS ALL IMMEDIATE")) {
            ps.execute();
        }
    }

    private static void connectionRefused(String name, String sqlState, String url, String user, String password) {
        try (Connection ignored = DriverManager.getConnection(url, user, password)) {
            check(name + " -> connected, but should not have", false);
        } catch (SQLException e) {
            check(name + " -> " + e.getSQLState() + ": " + SqlErrors.message(e),
                    sqlState.equals(e.getSQLState()) && !SqlErrors.message(e).startsWith("Unexpected"));
        }
    }

    /** The "postgres" database exists in every installation, but has no gpuhub tables. */
    private static void tablesMissing(DbConfig config) {
        String url = urlWithDatabase(config, "postgres");
        try (Connection c = DriverManager.getConnection(url, config.user(), config.password())) {
            new UserDao(c).search(null, null, null, null);
            check("E28 database without the gpuhub tables -> no error", false);
        } catch (SQLException e) {
            check("E28 database without the gpuhub tables -> " + e.getSQLState() + ": " + SqlErrors.message(e),
                    "42P01".equals(e.getSQLState()));
        }
    }

    /**
     * Stopping PostgreSQL ends every open connection with 57P01 ("terminating connection due to
     * administrator command"). pg_terminate_backend does the same to one connection, so this
     * case inserts a user, cuts its own connection, and then lets Transactions.run commit.
     */
    private static void serverStoppedMidTransaction() throws SQLException {
        String got;
        try {
            Transactions.run(c -> {
                new UserDao(c).insert(user("zzerrkill", "PhD"));
                try (Connection other = Database.open();
                     PreparedStatement ps = other.prepareStatement("SELECT pg_terminate_backend(?)")) {
                    ps.setInt(1, backendPid(c));
                    ps.executeQuery().close();
                }
                return null;
            });
            got = NO_ERROR;
        } catch (SQLException e) {
            got = e.getSQLState() + ": " + SqlErrors.message(e);
        }
        boolean kept = Transactions.run(c -> !new UserDao(c).search("zzerrkill", null, null, null).isEmpty());
        check("E29 connection lost before commit -> " + got + "; user kept: " + kept,
                got.startsWith("57P01") && !kept);
    }

    private static int backendPid(Connection c) throws SQLException {
        try (PreparedStatement ps = c.prepareStatement("SELECT pg_backend_pid()");
             ResultSet rs = ps.executeQuery()) {
            rs.next();
            return rs.getInt(1);
        }
    }

    // ------------------------------------------------------------------
    // Test rows
    // ------------------------------------------------------------------

    /**
     * A Faculty PI and a PhD student who is not in the group; a group with a 10 GPU-hour quota;
     * a node with 100 GB of NVMe and two GPUs (slot 0 available, slot 1 in maintenance); an
     * environment; a model with versions v1 and v2 of 60 GB each, where only v1 is verified for
     * the environment and only v1 is staged on the node.
     */
    private static Fixture createFixture(Connection c) throws SQLException {
        int pi = new UserDao(c).insert(user("zzerr1", "Faculty"));
        int phd = new UserDao(c).insert(user("zzerr2", "PhD"));
        int groupId = GroupService.create(c, group("ZZ Err Group", pi));
        int nodeId = new NodeDao(c).insert(new ComputeNode(0, "zzerr-node", "gpu", 8, 64,
                new BigDecimal("0.10"), new BigDecimal("12.4"), "UP", null));
        int typeId = new GpuTypeDao(c).insert(new GpuType(0, "ZZERR-GPU", "NVIDIA", "Test", 24,
                new BigDecimal("8.6"), BigDecimal.TEN, true));
        int gpuA = new GpuDao(c).insert(gpu(nodeId, 0, typeId, "ZZERR-A", "AVAILABLE"));
        int gpuB = new GpuDao(c).insert(gpu(nodeId, 1, typeId, "ZZERR-B", "MAINTENANCE"));
        int env1 = new EnvDao(c).insert(new SoftwareEnv(0, "zzerr-env1", "3.11", new BigDecimal("12.1"), "PyTorch", "2.4", null, null));
        int modelId = new ModelDao(c).insert(new AiModel(0, "ZZERR-Model", "LLM", "PyTorch", "MIT", null, pi, null, null));
        for (String tag : List.of("v1", "v2")) {
            new ModelVersionDao(c).insert(new ModelVersion(modelId, tag, BigDecimal.TEN, "bf16",
                    new BigDecimal("20.0"), new BigDecimal("60.0"), null, false));
        }
        new CompatibilityDao(c).insert(new Compatibility(env1, modelId, "v1", LocalDate.of(2026, 1, 1), null));
        new StagedCopyDao(c).insert(new StagedCopy(nodeId, modelId, "v1", "/zzerr/v1", LocalDate.of(2026, 1, 1)));
        return new Fixture(pi, phd, groupId, nodeId, gpuA, gpuB, env1, modelId);
    }

    private static ClusterUser user(String netId, String role) {
        return new ClusterUser(0, netId, "Err Test", netId + "@example.edu", role, false, true, null);
    }

    private static ResearchGroup group(String name, int piUserId) {
        return new ResearchGroup(0, name, "Testing", piUserId, BigDecimal.TEN, null);
    }

    private static Gpu gpu(int nodeId, int slot, int typeId, String serial, String status) {
        return new Gpu(0, nodeId, slot, typeId, serial, status, LocalDate.of(2026, 1, 1));
    }

    private static int gpuTypeOf(Connection c, Fixture f) throws SQLException {
        return new GpuDao(c).findById(f.gpuA()).orElseThrow().gpuTypeId();
    }

    /** A reservation from T10 + fromHour to T10 + toHour. */
    private static Reservation reservation(int userId, int groupId, int fromHour, int toHour) {
        return new Reservation(0, userId, groupId, T10.plusHours(fromHour), T10.plusHours(toHour),
                "zzerr", "CONFIRMED", NOW);
    }

    /** Books like the Booking screen does: one reservation, one row per GPU. */
    private static int book(Connection c, Fixture f, int fromHour, int toHour, Integer... gpuIds) throws SQLException {
        return BookingService.book(c, reservation(f.piId(), f.groupId(), fromHour, toHour), List.of(gpuIds));
    }

    private static Job queuedJob(int reservationId, int envId) {
        return new Job(0, reservationId, envId, "zzerr-job", T10, null, null, "QUEUED", null, null, null);
    }

    // ------------------------------------------------------------------
    // Helpers
    // ------------------------------------------------------------------

    private static DbConfig loadConfig() throws SQLException {
        try {
            return DbConfig.load();
        } catch (java.io.IOException e) {
            throw new SQLException(e.getMessage(), "08001", e);
        }
    }

    /** The configured URL with another database name, e.g. .../gpuhub?x=y becomes .../postgres?x=y. */
    private static String urlWithDatabase(DbConfig config, String database) {
        return config.url().replaceFirst("/[^/?]*(?=\\?|$)", "/" + database);
    }

    /** The expected message as a regular expression, where %d matches a number. */
    private static String toRegex(String message) {
        return java.util.regex.Pattern.quote(message).replace("%d", "\\E\\d+\\Q");
    }

    private static void check(String name, boolean ok) {
        System.out.println((ok ? "PASS  " : "FAIL  ") + name);
        if (ok) {
            passed++;
        } else {
            failed++;
        }
    }
}
