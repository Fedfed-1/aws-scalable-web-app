const levels = { debug: 10, info: 20, warn: 30, error: 40 };

export function createLogger(level = "info") {
  const threshold = levels[level] ?? levels.info;

  function write(severity, message, fields = {}) {
    if ((levels[severity] ?? levels.info) < threshold) return;
    const line = JSON.stringify({
      time: new Date().toISOString(),
      level: severity,
      message,
      ...fields
    });
    if (severity === "error" || severity === "warn") {
      process.stderr.write(`${line}\n`);
    } else {
      process.stdout.write(`${line}\n`);
    }
  }

  return {
    debug: (message, fields) => write("debug", message, fields),
    info: (message, fields) => write("info", message, fields),
    warn: (message, fields) => write("warn", message, fields),
    error: (message, fields) => write("error", message, fields)
  };
}
