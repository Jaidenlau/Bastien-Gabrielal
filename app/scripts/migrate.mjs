// Runs the idempotent database setup (db/deploy_all.sql) on app startup, so the
// production database is created/updated automatically on every deploy — no psql,
// no manual step. Safe to run repeatedly (deploy_all.sql is fully idempotent).
// Best-effort: if it can't run, it logs and lets the server start anyway.
import fs from "node:fs";
import path from "node:path";
import pg from "pg";

// Load .env.local for local runs (production uses real env vars).
try {
  const envPath = path.join(process.cwd(), ".env.local");
  if (fs.existsSync(envPath)) {
    for (const line of fs.readFileSync(envPath, "utf8").split("\n")) {
      const m = line.match(/^\s*([A-Z0-9_]+)\s*=\s*(.*)\s*$/);
      if (m && !process.env[m[1]]) process.env[m[1]] = m[2].replace(/^["']|["']$/g, "");
    }
  }
} catch {}

const url = process.env.DATABASE_URL;
if (!url) {
  console.log("[migrate] no DATABASE_URL set — skipping (server will start).");
  process.exit(0);
}

const candidates = [
  process.env.MIGRATE_SQL,
  path.join(process.cwd(), "db", "deploy_all.sql"),
  path.join(process.cwd(), "..", "db", "deploy_all.sql"),
].filter(Boolean);
const sqlPath = candidates.find((p) => {
  try { return fs.existsSync(p); } catch { return false; }
});
if (!sqlPath) {
  console.log("[migrate] deploy_all.sql not found — skipping (server will start).");
  process.exit(0);
}

// Hosts that speak plaintext: loopback, and Railway's private network — asking
// either for TLS fails with "The server does not support SSL connections".
function useSsl(connUrl) {
  const override = process.env.DATABASE_SSL;
  if (override) return override.toLowerCase() === "true";
  return !/localhost|127\.0\.0\.1|\.railway\.internal/.test(connUrl);
}

const sql = fs.readFileSync(sqlPath, "utf8");
const pool = new pg.Pool({
  connectionString: url,
  ssl: useSsl(url) ? { rejectUnauthorized: false } : false,
});

(async () => {
  const start = Date.now();
  try {
    // 1. Base schema + phases 1–3 (creates the `market` enum among everything else).
    await pool.query(sql);

    // 2. Market expansion. A new enum value cannot be used in the same batch that
    // adds it, so add the values here (each auto-committed, the type now exists),
    // then run the market schema+seed that references them — from a separate file.
    for (const code of ["CA", "BR", "ID", "PH", "SA"]) {
      try { await pool.query(`alter type market add value if not exists '${code}'`); } catch { /* exists */ }
    }
    const marketsPath = [
      path.join(process.cwd(), "db", "deploy_markets.sql"),
      path.join(process.cwd(), "..", "db", "deploy_markets.sql"),
    ].find((p) => { try { return fs.existsSync(p); } catch { return false; } });
    if (marketsPath) await pool.query(fs.readFileSync(marketsPath, "utf8"));

    console.log(`[migrate] database is up to date (${Date.now() - start}ms).`);
  } catch (e) {
    // Don't take the site down for a migration hiccup — log and start anyway.
    console.error("[migrate] error (continuing to start server):", e.message);
  } finally {
    await pool.end().catch(() => {});
  }
  process.exit(0);
})();
