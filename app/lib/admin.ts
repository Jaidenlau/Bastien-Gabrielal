// Who can see the admin dashboard. Configure ADMIN_EMAILS (comma-separated) in
// the environment; falls back to the seeded owner account so it works out of the
// box. Everything admin-gated checks this on the server.
export function isAdmin(email: string | null | undefined): boolean {
  if (!email) return false;
  const e = email.toLowerCase();
  const env = (process.env.ADMIN_EMAILS || "")
    .split(",").map((s) => s.trim().toLowerCase()).filter(Boolean);
  const list = env.length ? env : ["bastien@bg.com"];
  return list.includes(e);
}
