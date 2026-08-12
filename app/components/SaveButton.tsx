"use client";
import { useState } from "react";

// Bookmark toggle. Server passes the initial state; toggling hits /api/saved.
// Logged-out users are sent to /login on first click.
export default function SaveButton({
  type, id, initialSaved, size = "md",
}: {
  type: "claim" | "competitor" | "need";
  id: string;
  initialSaved: boolean;
  size?: "sm" | "md";
}) {
  const [saved, setSaved] = useState(initialSaved);
  const [busy, setBusy] = useState(false);

  async function toggle() {
    if (busy) return;
    setBusy(true);
    try {
      const r = await fetch("/api/saved", {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ type, id }),
      });
      if (r.status === 401) { window.location.href = "/login?next=" + encodeURIComponent(location.pathname); return; }
      const d = await r.json();
      setSaved(!!d.saved);
    } catch { /* leave as-is */ } finally {
      setBusy(false);
    }
  }

  const pad = size === "sm" ? "px-2.5 py-1 text-xs" : "px-3 py-1.5 text-sm";
  return (
    <button
      onClick={toggle}
      disabled={busy}
      aria-pressed={saved}
      title={saved ? "Remove from your library" : "Save to your library"}
      className={`inline-flex items-center gap-1.5 rounded-lg border font-medium transition-colors ${pad} ${
        saved ? "border-plum-400 bg-plum-50 text-plum-700" : "border-line bg-surface text-muted hover:text-ink hover:border-plum-300"
      } disabled:opacity-60`}
    >
      <svg width="14" height="14" viewBox="0 0 24 24" fill={saved ? "currentColor" : "none"} stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round" aria-hidden>
        <path d="M6 4h12a1 1 0 0 1 1 1v15l-7-4-7 4V5a1 1 0 0 1 1-1z" />
      </svg>
      {saved ? "Saved" : "Save"}
    </button>
  );
}
