"use client";

import { useState } from "react";

export default function LoginPage() {
  const [mode, setMode] = useState<"signin" | "signup">("signin");
  const [email, setEmail] = useState("");
  const [password, setPassword] = useState("");
  const [error, setError] = useState("");
  const [busy, setBusy] = useState(false);

  async function submit(e: React.FormEvent) {
    e.preventDefault();
    setError("");
    setBusy(true);
    try {
      const res = await fetch(`/api/auth/${mode === "signup" ? "signup" : "login"}`, {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ email, password }),
      });
      const data = await res.json();
      if (!res.ok) {
        setError(data.error || "Something went wrong.");
        setBusy(false);
        return;
      }
      const next = new URLSearchParams(window.location.search).get("next") || "/";
      window.location.href = next;
    } catch {
      setError("Network error. Please try again.");
      setBusy(false);
    }
  }

  return (
    <main className="min-h-screen grid place-items-center bg-gradient-to-br from-plum-50 via-[#FBF1EA] to-canvas px-6">
      <div className="w-full max-w-sm">
        <div className="flex items-center gap-2.5 mb-6 justify-center">
          <span className="grid h-9 w-9 place-items-center rounded-lg bg-plum-600 text-white font-serif text-lg">V</span>
          <div className="leading-tight text-center">
            <div className="text-sm font-semibold tracking-tight">Verified Knowledge Base</div>
            <div className="text-[11px] text-muted -mt-0.5">Pregnancy &amp; Postpartum</div>
          </div>
        </div>

        <div className="card p-6">
          <h1 className="font-serif text-2xl font-semibold tracking-tight text-center">
            {mode === "signin" ? "Welcome back" : "Create your account"}
          </h1>
          <p className="text-sm text-muted text-center mt-1 mb-5">
            {mode === "signin" ? "Sign in to continue." : "It only takes a moment."}
          </p>

          <form onSubmit={submit} className="space-y-3">
            <input
              type="email"
              required
              autoComplete="email"
              value={email}
              onChange={(e) => setEmail(e.target.value)}
              placeholder="Email"
              className="w-full rounded-xl border border-line bg-surface px-4 py-3 text-[15px] outline-none focus:border-plum-400"
            />
            <input
              type="password"
              required
              value={password}
              onChange={(e) => setPassword(e.target.value)}
              placeholder="Password"
              className="w-full rounded-xl border border-line bg-surface px-4 py-3 text-[15px] outline-none focus:border-plum-400"
            />
            {error && <p className="text-sm text-anec-fg">{error}</p>}
            <button type="submit" disabled={busy} className="btn-primary w-full justify-center disabled:opacity-60">
              {busy ? "…" : mode === "signin" ? "Sign in" : "Create account"}
            </button>
          </form>

          <p className="text-sm text-muted text-center mt-4">
            {mode === "signin" ? "New here?" : "Already have an account?"}{" "}
            <button
              onClick={() => { setMode(mode === "signin" ? "signup" : "signin"); setError(""); }}
              className="text-plum-700 font-medium hover:underline"
            >
              {mode === "signin" ? "Create an account" : "Sign in"}
            </button>
          </p>
        </div>

        <p className="text-center mt-4">
          <a href="/" className="text-sm text-muted hover:text-ink">← Continue without an account</a>
        </p>
      </div>
    </main>
  );
}
