import { createApp } from "./app.js";
import { loadConfig } from "./lib/config.js";
import { createDatabase } from "./lib/db.js";
import { getInstanceIdentity } from "./lib/instance.js";
import { createLogger } from "./lib/logger.js";

const config = loadConfig();
const logger = createLogger(config.logLevel);
const db = createDatabase(config, logger);
const app = createApp({ db, config, logger });

const server = app.listen(config.port, async () => {
  const instance = await getInstanceIdentity();
  logger.info("taskboard started", {
    port: config.port,
    environment: config.nodeEnv,
    version: config.appVersion,
    instance
  });
});

server.keepAliveTimeout = 65_000;
server.headersTimeout = 66_000;

db.initialize()
  .then((ready) => {
    if (!ready) logger.warn("taskboard is running without a ready database");
  })
  .catch((error) => logger.error("unexpected database initialization failure", { error: error.message }));

let shuttingDown = false;
async function shutdown(signal) {
  if (shuttingDown) return;
  shuttingDown = true;
  logger.info("shutting down", { signal });
  const forceExit = setTimeout(() => process.exit(1), 25_000);
  forceExit.unref();

  server.close(async () => {
    await db.close();
    logger.info("shutdown complete");
    process.exit(0);
  });
}

process.on("SIGTERM", () => shutdown("SIGTERM"));
process.on("SIGINT", () => shutdown("SIGINT"));
process.on("unhandledRejection", (reason) => logger.error("unhandled rejection", { reason: String(reason) }));
