"use client";
import { useState } from "react";

// A private, per-user note on a claim. Only the owner sees it. Server passes the
// initial note and whether the visitor is logged in.
export default function ClaimNote({
  claimId, initialNote, authed,
}: {
  claimId: string;
  initialNote: string;
  authed: boolean;
}) {
  const [body, setBody] = useState(initialNote);
  const [saved, setSaved] = useState(initialNote);
  const [busy, setBusy] = useState(false);
  const [msg, setMsg] = useState("");

  if (!authed) {
    return (
      <div className="rounded-xl border border-line bg-surface p-4 text-sm text-muted">
        <a href={"/login?next=" + `/claim/${claimId}`} className="font-medium text-plum-700 underline">Log in</a> to keep a private note on this claim (e.g. &quot;ask my doctor about this&quot;).
      </div>
    );
  }

  async function save() {
    if (busy) return;
    setBusy(true);
    setMsg("");
    try {
      const r = await fetch("/api/notes", {
        method: "POST",
        headers: { "content-type": "application/json" },
        body: JSON.stringify({ claimId, body }),
      });
      const d = await r.json();
      setSaved(d.body ?? "");
      setBody(d.body ?? "");
      setMsg(d.body ? "Saved" : "Cleared");
    } catch {
      setMsg("Couldn't save — try again.");
    } finally {
      setBusy(false);
    }
  }

  const dirty = body.trim() !== saved.trim();
  return (
    <div>
      <textarea
        value={body}
        onChange={(e) => setBody(e.target.value)}
        rows={3}
        maxLength={2000}
        placeholder="Private note — only you can see this."
        className="w-full rounded-xl border border-line bg-surface px-3 py-2.5 text-sm outline-none focus:border-plum-400 resize-y"
      />
      <div className="mt-2 flex items-center gap-3">
        <button
          onClick={save}
          disabled={!dirty || busy}
          className="btn-primary px-3 py-1.5 text-sm disabled:opacity-50"
        >
          {busy ? "Saving…" : "Save note"}
        </button>
        {msg && <span className="text-xs text-muted">{msg}</span>}
      </div>
    </div>
  );
}
