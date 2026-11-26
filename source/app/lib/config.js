import path from "node:path";
import { fileURLToPath } from "node:url";

const appDir = path.resolve(path.dirname(fileURLToPath(import.meta.url)), "..");

function number(value, fallback) {
  const parsed = Number.parseInt(value ?? "", 10);
  return Number.isFinite(parsed) ? parsed : fallback;
}

export function loadConfig(overrides = {}) {
  return {
    appName: "TaskBoard",
    appVersion: process.env.APP_VERSION || "dev",
    port: number(process.env.PORT, 3000),
    nodeEnv: process.env.NODE_ENV || "development",
    logLevel: process.env.LOG_LEVEL || "info",
    awsRegion: process.env.AWS_REGION || process.env.AWS_DEFAULT_REGION || "us-east-1",
    staticDir: process.env.STATIC_DIR || path.resolve(appDir, "..", "static"),
    db: {
      host: process.env.DB_HOST || "",
      port: number(process.env.DB_PORT, 3306),
      database: process.env.DB_NAME || "taskboard",
      secretArn: process.env.DB_SECRET_ARN || "",
      user: process.env.DB_USER || "",
      password: process.env.DB_PASSWORD || "",
      poolSize: number(process.env.DB_POOL_SIZE, 10)
    },
    ...overrides
  };
}
