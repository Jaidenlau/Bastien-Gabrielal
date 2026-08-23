import crypto from "crypto";

// Minimal accounts: scrypt-hashed passwords + a signed session cookie.
// The cookie is `base64url(email).hmac` — verifiable at the edge (middleware)
// with Web Crypto, and signed here with Node crypto. English is the source of truth.

export const SESSION_COOKIE = "whkb_session";

function secret(): string {
  return process.env.AUTH_SECRET || "dev-secret-change-me";
}

export function hashPassword(pw: string): string {
  const salt = crypto.randomBytes(16).toString("hex");
  const hash = crypto.scryptSync(pw, salt, 64).toString("hex");
  return `${salt}:${hash}`;
}

export function verifyPassword(pw: string, stored: string): boolean {
  const [salt, hash] = (stored || "").split(":");
  if (!salt || !hash) return false;
  const h = crypto.scryptSync(pw, salt, 64).toString("hex");
  const a = Buffer.from(h, "hex");
  const b = Buffer.from(hash, "hex");
  return a.length === b.length && crypto.timingSafeEqual(a, b);
}

export function makeSession(email: string): string {
  const payload = Buffer.from(email.toLowerCase()).toString("base64url");
  const sig = crypto.createHmac("sha256", secret()).update(payload).digest("hex");
  return `${payload}.${sig}`;
}

// Returns the signed-in email if the cookie is valid, else null. Used to show
// the right thing in the nav (Log in vs Sign out) — the site itself is public.
export function readSession(token: string | undefined): string | null {
  if (!token) return null;
  const [payload, sig] = token.split(".");
  if (!payload || !sig) return null;
  const expected = crypto.createHmac("sha256", secret()).update(payload).digest("hex");
  if (expected !== sig) return null;
  try {
    return Buffer.from(payload, "base64url").toString("utf8");
  } catch {
    return null;
  }
}

// Who may use the team tools (ingest console). If ADMIN_EMAILS is set, restrict
// to that allowlist; otherwise any logged-in account qualifies (fine for the
// current small team). Kept here so pages can gate without importing routes.
export function consoleAllowed(email: string | null): boolean {
  if (!email) return false;
  const list = (process.env.ADMIN_EMAILS || "").split(",").map((s) => s.trim().toLowerCase()).filter(Boolean);
  return list.length ? list.includes(email.toLowerCase()) : true;
}
