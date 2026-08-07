import { Pool } from "pg";

// Single pooled connection to the shared spine (Postgres + pgvector).

// Hosts that speak plaintext: loopback, and Railway's private network — asking
// either for TLS fails with "The server does not support SSL connections".
// Managed providers reached over the internet (Supabase, Railway's public proxy)
// do require it. Set DATABASE_SSL=true/false to override the guess.
function useSsl(url: string | undefined): boolean {
  const override = process.env.DATABASE_SSL;
  if (override) return override.toLowerCase() === "true";
  if (!url) return false;
  return !/localhost|127\.0\.0\.1|\.railway\.internal/.test(url);
}

let _pool: Pool | null = null;
export function pool(): Pool {
  if (!_pool) {
    const url = process.env.DATABASE_URL;
    if (!url) {
      // Without this, pg silently defaults to localhost:5432 and every page
      // dies with an opaque ECONNREFUSED instead of naming the real problem.
      throw new Error(
        "DATABASE_URL is not set. Add it to the service's environment variables."
      );
    }
    _pool = new Pool({
      connectionString: url,
      ssl: useSsl(url) ? { rejectUnauthorized: false } : false,
      max: 5,
    });
  }
  return _pool;
}

export async function q<T = any>(text: string, params: any[] = []): Promise<T[]> {
  const res = await pool().query(text, params);
  return res.rows as T[];
}
