import { q } from "./db";

// Role lookups, kept out of lib/auth so that module stays free of DB imports
// (it's used for the client-safe session constant). Admins see the business
// tools and console; viewers (the default) see the consumer product only.
export async function getRole(email: string | null | undefined): Promise<string> {
  if (!email) return "anon";
  try {
    const [r] = await q<{ role: string }>(`select role from users where lower(email) = lower($1)`, [email]);
    return r?.role || "viewer";
  } catch {
    return "viewer";
  }
}

export async function isAdmin(email: string | null | undefined): Promise<boolean> {
  if (!email) return false;
  return (await getRole(email)) === "admin";
}
