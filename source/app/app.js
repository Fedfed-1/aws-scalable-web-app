import crypto from "node:crypto";
import fs from "node:fs";
import path from "node:path";
import { fileURLToPath } from "node:url";
import express from "express";
import rateLimit from "express-rate-limit";
import helmet from "helmet";
import { isValidStatus } from "./lib/db.js";
import { getInstanceIdentity } from "./lib/instance.js";
import { createLogger } from "./lib/logger.js";

const appDir = path.dirname(fileURLToPath(import.meta.url));

function integerId(value) {
  const parsed = Number.parseInt(value, 10);
  return Number.isInteger(parsed) && parsed > 0 ? parsed : null;
}

const handle = (handler) => (req, res, next) => Promise.resolve(handler(req, res, next)).catch(next);

export function createApp({ db, config, logger = createLogger(config.logLevel), getIdentity = getInstanceIdentity }) {
  const app = express();
  const view = fs
    .readFileSync(path.join(appDir, "views", "index.html"), "utf8")
    .replaceAll("__APP_VERSION__", config.appVersion);

  app.disable("x-powered-by");
  app.set("trust proxy", 2);
  app.use(
    helmet({
      contentSecurityPolicy: {
        directives: {
          defaultSrc: ["'self'"],
          scriptSrc: ["'self'"],
          styleSrc: ["'self'"],
          imgSrc: ["'self'", "data:"],
          connectSrc: ["'self'"],
          fontSrc: ["'self'"],
          objectSrc: ["'none'"],
          baseUri: ["'self'"],
          formAction: ["'self'"],
          frameAncestors: ["'none'"]
        }
      },
      referrerPolicy: { policy: "strict-origin-when-cross-origin" }
    })
  );
  app.use(express.json({ limit: "16kb" }));
  app.use((req, res, next) => {
    const started = process.hrtime.bigint();
    const requestId = crypto.randomUUID();
    res.setHeader("X-Request-Id", requestId);
    res.on("finish", () => {
      const durationMs = Number(process.hrtime.bigint() - started) / 1e6;
      logger.info("request completed", {
        requestId,
        method: req.method,
        path: req.path,
        status: res.statusCode,
        durationMs: Math.round(durationMs)
      });
    });
    next();
  });

  if (fs.existsSync(config.staticDir)) {
    app.use("/static", express.static(config.staticDir, { index: false, maxAge: "1h" }));
  }

  const limiter = (options) =>
    config.rateLimit === false ? (req, res, next) => next() : rateLimit(options);
  const readLimiter = limiter({ windowMs: 60_000, limit: 120, standardHeaders: "draft-7", legacyHeaders: false });
  const writeLimiter = limiter({ windowMs: 60_000, limit: 30, standardHeaders: "draft-7", legacyHeaders: false });

  app.get("/", (req, res) => {
    res.setHeader("Cache-Control", "no-store");
    res.type("html").send(view);
  });

  app.get("/api/health", handle(async (req, res) => {
    const [database, instance] = await Promise.all([db.ping(), getIdentity()]);
    const healthy = database.ok || database.reason === "not_configured";
    res.status(healthy ? 200 : 503).json({
      status: healthy ? (database.ok ? "healthy" : "degraded") : "unhealthy",
      service: "taskboard",
      version: config.appVersion,
      database: database.ok ? "ok" : database.reason,
      databaseLatencyMs: database.latencyMs,
      instance,
      timestamp: new Date().toISOString()
    });
  }));

  app.get("/api/info", handle(async (req, res) => {
    const instance = await getIdentity();
    res.json({
      service: config.appName,
      version: config.appVersion,
      environment: config.nodeEnv,
      node: process.version,
      uptimeSeconds: Math.round(process.uptime()),
      instance
    });
  }));

  app.get("/api/tasks", readLimiter, handle(async (req, res) => {
    if (!db.configured) {
      return res.status(503).json({ error: "The database is not configured.", code: "DATABASE_NOT_CONFIGURED" });
    }
    const tasks = await db.listTasks();
    res.json({ tasks });
  }));

  app.post("/api/tasks", writeLimiter, handle(async (req, res) => {
    if (!db.configured) {
      return res.status(503).json({ error: "The database is not configured.", code: "DATABASE_NOT_CONFIGURED" });
    }
    const title = typeof req.body?.title === "string" ? req.body.title.trim() : "";
    const status = req.body?.status ?? "todo";
    if (title.length === 0 || title.length > 120) {
      return res.status(400).json({ error: "Title must be between 1 and 120 characters.", code: "INVALID_TITLE" });
    }
    if (!isValidStatus(status)) {
      return res.status(400).json({ error: "Status must be todo, in_progress or done.", code: "INVALID_STATUS" });
    }
    const task = await db.createTask({ title, status });
    res.status(201).json({ task });
  }));

  app.patch("/api/tasks/:id", writeLimiter, handle(async (req, res) => {
    if (!db.configured) {
      return res.status(503).json({ error: "The database is not configured.", code: "DATABASE_NOT_CONFIGURED" });
    }
    const id = integerId(req.params.id);
    if (!id) return res.status(400).json({ error: "Invalid task id.", code: "INVALID_ID" });
    if (!isValidStatus(req.body?.status)) {
      return res.status(400).json({ error: "Status must be todo, in_progress or done.", code: "INVALID_STATUS" });
    }
    const task = await db.updateTask(id, { status: req.body.status });
    if (!task) return res.status(404).json({ error: "Task not found.", code: "NOT_FOUND" });
    res.json({ task });
  }));

  app.delete("/api/tasks/:id", writeLimiter, handle(async (req, res) => {
    if (!db.configured) {
      return res.status(503).json({ error: "The database is not configured.", code: "DATABASE_NOT_CONFIGURED" });
    }
    const id = integerId(req.params.id);
    if (!id) return res.status(400).json({ error: "Invalid task id.", code: "INVALID_ID" });
    const deleted = await db.deleteTask(id);
    if (!deleted) return res.status(404).json({ error: "Task not found.", code: "NOT_FOUND" });
    res.status(204).end();
  }));

  app.use("/api", (req, res) => res.status(404).json({ error: "Endpoint not found.", code: "NOT_FOUND" }));

  app.use((error, req, res, next) => {
    logger.error("unhandled request error", { error: error.message, path: req.path });
    if (res.headersSent) return next(error);
    res.status(500).json({ error: "Something went wrong.", code: "INTERNAL_ERROR" });
  });

  return app;
}
