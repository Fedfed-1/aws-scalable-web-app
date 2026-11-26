import assert from "node:assert/strict";
import { after, before, describe, test } from "node:test";
import { createApp } from "../app.js";
import { loadConfig } from "../lib/config.js";
import { createLogger } from "../lib/logger.js";

const identity = { id: "i-0123456789abcdef0", az: "us-east-1a", region: "us-east-1", type: "t3.micro", source: "test" };

function makeDb(overrides = {}) {
  let tasks = [
    { id: 1, title: "Ship the diagram", status: "done", createdAt: "2026-11-01T10:00:00Z" },
    { id: 2, title: "Test failover", status: "in_progress", createdAt: "2026-11-02T10:00:00Z" }
  ];

  return {
    configured: true,
    ping: async () => ({ ok: true, latencyMs: 2 }),
    listTasks: async () => tasks,
    createTask: async ({ title, status }) => {
      const task = { id: tasks.length + 1, title, status, createdAt: "2026-11-03T10:00:00Z" };
      tasks = [task, ...tasks];
      return task;
    },
    updateTask: async (id, { status }) => {
      const task = tasks.find((item) => item.id === id);
      if (!task) return null;
      task.status = status;
      return task;
    },
    deleteTask: async (id) => {
      const before = tasks.length;
      tasks = tasks.filter((item) => item.id !== id);
      return tasks.length < before;
    },
    ...overrides
  };
}

async function startServer(app) {
  const server = app.listen(0, "127.0.0.1");
  await new Promise((resolve) => server.once("listening", resolve));
  const { port } = server.address();
  return { server, base: `http://127.0.0.1:${port}` };
}

const config = loadConfig({ rateLimit: false, logLevel: "error" });
const logger = createLogger("error");

describe("TaskBoard API", () => {
  let server;
  let base;

  before(async () => {
    const app = createApp({ db: makeDb(), config, logger, getIdentity: async () => identity });
    ({ server, base } = await startServer(app));
  });

  after(() => new Promise((resolve) => server.close(resolve)));

  test("health returns instance and database state", async () => {
    const response = await fetch(`${base}/api/health`);
    assert.equal(response.status, 200);
    const body = await response.json();
    assert.equal(body.status, "healthy");
    assert.equal(body.database, "ok");
    assert.equal(body.instance.az, "us-east-1a");
  });

  test("security headers are present and framework identity is hidden", async () => {
    const response = await fetch(`${base}/`);
    assert.equal(response.status, 200);
    assert.equal(response.headers.get("x-powered-by"), null);
    assert.match(response.headers.get("content-security-policy"), /default-src 'self'/);
    assert.match(response.headers.get("x-content-type-options"), /nosniff/);
  });

  test("tasks can be listed and created with validation", async () => {
    const list = await (await fetch(`${base}/api/tasks`)).json();
    assert.equal(list.tasks.length, 2);

    const bad = await fetch(`${base}/api/tasks`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ title: "   " })
    });
    assert.equal(bad.status, 400);

    const created = await fetch(`${base}/api/tasks`, {
      method: "POST",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ title: "Review WAF rules" })
    });
    assert.equal(created.status, 201);
    const body = await created.json();
    assert.equal(body.task.status, "todo");
    assert.equal(body.task.title, "Review WAF rules");
  });

  test("task status updates are validated", async () => {
    const invalid = await fetch(`${base}/api/tasks/1`, {
      method: "PATCH",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ status: "blocked" })
    });
    assert.equal(invalid.status, 400);

    const updated = await fetch(`${base}/api/tasks/1`, {
      method: "PATCH",
      headers: { "Content-Type": "application/json" },
      body: JSON.stringify({ status: "in_progress" })
    });
    assert.equal(updated.status, 200);
    assert.equal((await updated.json()).task.status, "in_progress");
  });

  test("missing tasks return 404 and deletes return 204", async () => {
    const missing = await fetch(`${base}/api/tasks/999`, { method: "DELETE" });
    assert.equal(missing.status, 404);

    const deleted = await fetch(`${base}/api/tasks/2`, { method: "DELETE" });
    assert.equal(deleted.status, 204);
  });

  test("unknown API routes return JSON 404", async () => {
    const response = await fetch(`${base}/api/nope`);
    assert.equal(response.status, 404);
    assert.equal((await response.json()).code, "NOT_FOUND");
  });
});

describe("TaskBoard degraded states", () => {
  test("unhealthy database returns 503", async () => {
    const db = makeDb({ ping: async () => ({ ok: false, reason: "ECONNREFUSED", latencyMs: null }) });
    const app = createApp({ db, config, logger, getIdentity: async () => identity });
    const { server, base } = await startServer(app);
    try {
      const response = await fetch(`${base}/api/health`);
      assert.equal(response.status, 503);
      assert.equal((await response.json()).database, "ECONNREFUSED");
    } finally {
      await new Promise((resolve) => server.close(resolve));
    }
  });

  test("unconfigured database is reported as degraded", async () => {
    const db = makeDb({ configured: false, ping: async () => ({ ok: false, reason: "not_configured", latencyMs: null }) });
    const app = createApp({ db, config, logger, getIdentity: async () => identity });
    const { server, base } = await startServer(app);
    try {
      const response = await fetch(`${base}/api/health`);
      assert.equal(response.status, 200);
      assert.equal((await response.json()).status, "degraded");
      assert.equal((await fetch(`${base}/api/tasks`)).status, 503);
    } finally {
      await new Promise((resolve) => server.close(resolve));
    }
  });
});
