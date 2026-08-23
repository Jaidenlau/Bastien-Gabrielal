import crypto from "node:crypto";
import { q, pool } from "./db";

export interface ApiKeyRow {
  id: string;
  key_prefix: string;
  label: string | null;
  kind: string;
  owner_email: string | null;
  call_count: number;
  last_used_at: string | null;
  revoked: boolean;
  created_at: string;
}

function sha256(s: string): string {
  return crypto.createHash("sha256").update(s).digest("hex");
}

// Generate a new key, store only its hash, and return the PLAINTEXT once.
export async function createApiKey(label: string, kind: "server" | "embed", owner: string | null): Promise<{ key: string; row: ApiKeyRow }> {
  const rand = crypto.randomBytes(24).toString("hex");
  const key = `vk_${kind === "embed" ? "embed" : "live"}_${rand}`;
  const prefix = key.slice(0, 16);
  const [row] = await q<ApiKeyRow>(
    `insert into api_keys (key_hash, key_prefix, label, kind, owner_email)
     values ($1,$2,$3,$4,$5)
     returning id, key_prefix, label, kind, owner_email, call_count, last_used_at, revoked, created_at`,
    [sha256(key), prefix, label || null, kind, owner]
  );
  return { key, row };
}

export async function listApiKeys(): Promise<ApiKeyRow[]> {
  try {
    return await q<ApiKeyRow>(
      `select id, key_prefix, label, kind, owner_email, call_count, last_used_at, revoked, created_at
       from api_keys order by revoked, created_at desc`
    );
  } catch {
    return [];
  }
}

export async function revokeApiKey(id: string): Promise<void> {
  await pool().query(`update api_keys set revoked = true where id = $1`, [id]);
}

// Verify a presented key. Returns the row if valid + active, else null. Best-effort
// usage accounting (never blocks the request).
export async function verifyApiKey(presented: string | null | undefined): Promise<ApiKeyRow | null> {
  if (!presented) return null;
  const key = presented.trim().replace(/^Bearer\s+/i, "");
  if (!/^vk_(live|embed)_[a-f0-9]{48}$/.test(key)) return null;
  try {
    const rows = await q<ApiKeyRow>(
      `select id, key_prefix, label, kind, owner_email, call_count, last_used_at, revoked, created_at
       from api_keys where key_hash = $1 and not revoked limit 1`,
      [sha256(key)]
    );
    const row = rows[0];
    if (!row) return null;
    pool().query(`update api_keys set call_count = call_count + 1, last_used_at = now() where id = $1`, [row.id]).catch(() => {});
    return row;
  } catch {
    return null;
  }
}

// Pull the key from either Authorization: Bearer … or x-api-key.
export function keyFromRequest(req: Request): string | null {
  const auth = req.headers.get("authorization");
  if (auth) return auth;
  return req.headers.get("x-api-key");
}

// The public API is called from other origins (the embed widget, partner sites),
// so every v1 response is CORS-open. Keys, not origins, are the access control.
export const CORS: Record<string, string> = {
  "Access-Control-Allow-Origin": "*",
  "Access-Control-Allow-Methods": "GET,POST,OPTIONS",
  "Access-Control-Allow-Headers": "authorization,x-api-key,content-type",
  "Cache-Control": "no-store",
};
