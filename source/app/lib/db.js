import mysql from "mysql2/promise";
import { GetSecretValueCommand, SecretsManagerClient } from "@aws-sdk/client-secrets-manager";

const CREDENTIAL_TTL_MS = 15 * 60 * 1000;
const VALID_STATUSES = new Set(["todo", "in_progress", "done"]);

const wait = (ms) => new Promise((resolve) => setTimeout(resolve, ms));

export function createDatabase(config, logger) {
  const { db } = config;
  const configured = Boolean(db.host);
  let pool = null;
  let credentials = null;
  let credentialsLoadedAt = 0;
  let secretsClient = null;

  async function loadCredentials(force = false) {
    if (!db.secretArn) {
      return { user: db.user, password: db.password };
    }
    if (!force && credentials && Date.now() - credentialsLoadedAt < CREDENTIAL_TTL_MS) {
      return credentials;
    }

    secretsClient ??= new SecretsManagerClient({ region: config.awsRegion });
    const response = await secretsClient.send(new GetSecretValueCommand({ SecretId: db.secretArn }));
    const secret = JSON.parse(response.SecretString);
    credentials = { user: secret.username, password: secret.password };
    credentialsLoadedAt = Date.now();
    return credentials;
  }

  async function buildPool(force = false) {
    const auth = await loadCredentials(force);
    const created = mysql.createPool({
      host: db.host,
      port: db.port,
      database: db.database,
      user: auth.user,
      password: auth.password,
      connectionLimit: db.poolSize,
      waitForConnections: true,
      queueLimit: 0,
      connectTimeout: 5000,
      enableKeepAlive: true,
      timezone: "Z"
    });
    return created;
  }

  async function getPool(force = false) {
    if (force && pool) {
      await pool.end().catch(() => {});
      pool = null;
    }
    pool ??= await buildPool(force);
    return pool;
  }

  async function resetPool() {
    if (pool) await pool.end().catch(() => {});
    pool = null;
  }

  async function run(operation) {
    let connectionPool = await getPool();
    try {
      return await operation(connectionPool);
    } catch (error) {
      if (error.code === "ER_ACCESS_DENIED_ERROR") {
        logger.warn("database credentials rejected, refreshing secret");
        connectionPool = await getPool(true);
        return operation(connectionPool);
      }
      throw error;
    }
  }

  async function initialize({ attempts = 30, delayMs = 5000 } = {}) {
    if (!configured) {
      logger.warn("database is not configured; task storage is disabled");
      return false;
    }

    for (let attempt = 1; attempt <= attempts; attempt += 1) {
      try {
        await run(async (connectionPool) => {
          await connectionPool.query(`
            CREATE TABLE IF NOT EXISTS tasks (
              id INT UNSIGNED NOT NULL AUTO_INCREMENT,
              title VARCHAR(120) NOT NULL,
              status ENUM('todo','in_progress','done') NOT NULL DEFAULT 'todo',
              created_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP,
              updated_at TIMESTAMP NOT NULL DEFAULT CURRENT_TIMESTAMP ON UPDATE CURRENT_TIMESTAMP,
              PRIMARY KEY (id),
              KEY idx_tasks_status (status)
            ) ENGINE=InnoDB DEFAULT CHARSET=utf8mb4 COLLATE=utf8mb4_unicode_ci
          `);
          const [[{ total }]] = await connectionPool.query("SELECT COUNT(*) AS total FROM tasks");
          if (total === 0) {
            await connectionPool.query(
              `INSERT INTO tasks (title, status) VALUES
                 ('Review the architecture diagram', 'done'),
                 ('Test Multi-AZ database failover', 'in_progress'),
                 ('Destroy the stack after the demo', 'todo')`
            );
          }
        });
        logger.info("database schema is ready", { attempt });
        return true;
      } catch (error) {
        logger.warn("database initialization failed", {
          attempt,
          attempts,
          error: error.code || error.message
        });
        if (attempt < attempts) await wait(delayMs);
      }
    }
    return false;
  }

  async function ping() {
    if (!configured) return { ok: false, reason: "not_configured", latencyMs: null };
    const started = Date.now();
    try {
      await run((connectionPool) => connectionPool.query("SELECT 1"));
      return { ok: true, latencyMs: Date.now() - started };
    } catch (error) {
      logger.error("database health check failed", { error: error.code || error.message });
      return { ok: false, reason: error.code || "database_error", latencyMs: null };
    }
  }

  async function listTasks() {
    return run(async (connectionPool) => {
      const [rows] = await connectionPool.query(
        `SELECT id, title, status,
                DATE_FORMAT(created_at, '%Y-%m-%dT%H:%i:%sZ') AS createdAt
           FROM tasks
          ORDER BY created_at DESC, id DESC
          LIMIT 100`
      );
      return rows;
    });
  }

  async function createTask({ title, status = "todo" }) {
    return run(async (connectionPool) => {
      const [result] = await connectionPool.execute(
        "INSERT INTO tasks (title, status) VALUES (?, ?)",
        [title, status]
      );
      const [rows] = await connectionPool.execute(
        `SELECT id, title, status,
                DATE_FORMAT(created_at, '%Y-%m-%dT%H:%i:%sZ') AS createdAt
           FROM tasks WHERE id = ?`,
        [result.insertId]
      );
      return rows[0];
    });
  }

  async function updateTask(id, { status }) {
    return run(async (connectionPool) => {
      const [result] = await connectionPool.execute("UPDATE tasks SET status = ? WHERE id = ?", [status, id]);
      if (result.affectedRows === 0) return null;
      const [rows] = await connectionPool.execute(
        `SELECT id, title, status,
                DATE_FORMAT(created_at, '%Y-%m-%dT%H:%i:%sZ') AS createdAt
           FROM tasks WHERE id = ?`,
        [id]
      );
      return rows[0];
    });
  }

  async function deleteTask(id) {
    return run(async (connectionPool) => {
      const [result] = await connectionPool.execute("DELETE FROM tasks WHERE id = ?", [id]);
      return result.affectedRows > 0;
    });
  }

  async function close() {
    await resetPool();
  }

  return {
    configured,
    initialize,
    ping,
    listTasks,
    createTask,
    updateTask,
    deleteTask,
    close,
    validStatuses: VALID_STATUSES
  };
}

export function isValidStatus(status) {
  return VALID_STATUSES.has(status);
}
