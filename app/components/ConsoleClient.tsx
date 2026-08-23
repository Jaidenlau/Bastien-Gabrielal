"use client";
import { useState } from "react";
import Link from "next/link";

const MARKET_OPTS = [
  { code: "US", label: "United States" },
  { code: "CN", label: "China" },
  { code: "EU", label: "Europe" },
  { code: "AU", label: "Australia" },
];
const SOURCE_TYPES = [
  { v: "public_health_body", label: "Public health body (NHS, CDC…)" },
  { v: "clinical_guideline", label: "Clinical guideline (ACOG, RANZCOG…)" },
  { v: "professional_org", label: "Professional organisation" },
  { v: "peer_reviewed", label: "Peer-reviewed study" },
  { v: "textbook", label: "Textbook / reference" },
  { v: "news", label: "News / other" },
];

interface Candidate {
  statement: string; quote: string; market: string; life_stage: string; topic_domain: string;
  status: "published" | "rejected"; reason?: string; detail?: string; entailment?: number | null;
  claimId?: string; embedded?: boolean;
}
interface Result {
  ok: boolean; error?: string; publisher?: string; url?: string; market?: string; sourceChars?: number;
  totals?: { drafted: number; grounded: number; duplicates: number; published: number; rejected: number; embedded: number };
  candidates?: Candidate[];
}

export default function ConsoleClient() {
  const [publisher, setPublisher] = useState("");
  const [url, setUrl] = useState("");
  const [market, setMarket] = useState("US");
  const [sourceType, setSourceType] = useState("public_health_body");
  const [mode, setMode] = useState<"url" | "text">("url");
  const [text, setText] = useState("");
  const [maxClaims, setMaxClaims] = useState(8);
  const [busy, setBusy] = useState(false);
  const [result, setResult] = useState<Result | null>(null);

  async function run() {
    if (busy) return;
    setBusy(true);
    setResult(null);
    try {
      const r = await fetch("/api/console/ingest", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ publisher, url, market, sourceType, maxClaims, text: mode === "text" ? text : undefined }),
      });
      setResult(await r.json());
    } catch {
      setResult({ ok: false, error: "Something went wrong reaching the pipeline." });
    } finally {
      setBusy(false);
    }
  }

  const t = result?.totals;

  return (
    <div className="grid gap-6 lg:grid-cols-[380px_1fr]">
      {/* FORM */}
      <div className="card p-5 h-fit">
        <div className="grid gap-3">
          <label className="block">
            <span className="text-[12px] font-medium text-muted">Source publisher</span>
            <input value={publisher} onChange={(e) => setPublisher(e.target.value)} placeholder="e.g. NHS, ACOG, CDC"
              className="mt-1 w-full rounded-lg border border-line bg-canvas px-3 py-2 text-sm outline-none focus:border-plum-400" />
          </label>
          <label className="block">
            <span className="text-[12px] font-medium text-muted">Source URL <span className="text-faint">(every claim links back to it)</span></span>
            <input value={url} onChange={(e) => setUrl(e.target.value)} placeholder="https://www.nhs.uk/…"
              className="mt-1 w-full rounded-lg border border-line bg-canvas px-3 py-2 text-sm outline-none focus:border-plum-400" />
          </label>
          <div className="grid grid-cols-2 gap-3">
            <label className="block">
              <span className="text-[12px] font-medium text-muted">Market</span>
              <select value={market} onChange={(e) => setMarket(e.target.value)}
                className="mt-1 w-full rounded-lg border border-line bg-canvas px-2.5 py-2 text-sm outline-none focus:border-plum-400">
                {MARKET_OPTS.map((m) => <option key={m.code} value={m.code}>{m.label}</option>)}
              </select>
            </label>
            <label className="block">
              <span className="text-[12px] font-medium text-muted">Max claims</span>
              <input type="number" min={1} max={12} value={maxClaims} onChange={(e) => setMaxClaims(Number(e.target.value))}
                className="mt-1 w-full rounded-lg border border-line bg-canvas px-3 py-2 text-sm outline-none focus:border-plum-400" />
            </label>
          </div>
          <label className="block">
            <span className="text-[12px] font-medium text-muted">Source type</span>
            <select value={sourceType} onChange={(e) => setSourceType(e.target.value)}
              className="mt-1 w-full rounded-lg border border-line bg-canvas px-2.5 py-2 text-sm outline-none focus:border-plum-400">
              {SOURCE_TYPES.map((s) => <option key={s.v} value={s.v}>{s.label}</option>)}
            </select>
          </label>

          {/* mode */}
          <div className="flex items-center gap-1 rounded-lg bg-canvas p-0.5">
            {([["url", "Fetch the URL"], ["text", "Paste the text"]] as const).map(([v, l]) => (
              <button key={v} onClick={() => setMode(v)}
                className={`flex-1 rounded-md px-2 py-1.5 text-[12px] font-medium transition-colors ${mode === v ? "bg-plum-600 text-white" : "text-muted hover:text-ink"}`}>{l}</button>
            ))}
          </div>
          {mode === "text" && (
            <textarea value={text} onChange={(e) => setText(e.target.value)} rows={8} placeholder="Paste the source page text here…"
              className="w-full rounded-lg border border-line bg-canvas px-3 py-2 text-[13px] outline-none focus:border-plum-400" />
          )}

          <button onClick={run} disabled={busy} className="btn-primary py-2.5 text-sm disabled:opacity-60">
            {busy ? "Running the pipeline…" : "Ingest"}
          </button>
          <p className="text-[11px] leading-relaxed text-muted">
            Runs the full verification pipeline: draft claims → confirm each quote word-for-word → adversarial
            entailment check → publish only what passes. Everything else goes to the{" "}
            <Link href="/review" className="text-plum-700 hover:underline">rejection ledger</Link>.
          </p>
        </div>
      </div>

      {/* RESULTS */}
      <div>
        {busy && (
          <div className="card p-8 text-center">
            <div className="text-sm text-muted animate-pulse">Reading the source, drafting claims, and checking each one against the four gates…</div>
            <div className="mt-1 text-[11px] text-faint">This can take up to a minute for a full page.</div>
          </div>
        )}

        {result && !busy && (
          result.ok ? (
            <div className="grid gap-4">
              {/* summary */}
              <div className="card p-4">
                <div className="flex flex-wrap items-baseline gap-x-4 gap-y-1">
                  <span className="text-sm font-semibold">{result.publisher} · {result.market}</span>
                  <span className="text-[12px] text-muted">{result.sourceChars?.toLocaleString()} chars read</span>
                </div>
                <div className="mt-3 grid grid-cols-2 sm:grid-cols-4 gap-2">
                  <Stat n={t?.drafted ?? 0} label="Drafted" />
                  <Stat n={t?.published ?? 0} label="Published" tone="good" />
                  <Stat n={(t?.rejected ?? 0) + (t?.duplicates ?? 0)} label="Not published" tone="warn" />
                  <Stat n={t?.embedded ?? 0} label="Embedded" />
                </div>
                {(t?.published ?? 0) > 0 && (t?.embedded ?? 0) === 0 && (
                  <p className="mt-3 text-[11px] text-muted">Published claims aren&apos;t embedded yet — set the OpenAI key in the environment and semantic search fills in automatically.</p>
                )}
              </div>

              {/* per-candidate log */}
              <div className="grid gap-2">
                {result.candidates?.map((c, i) => (
                  <div key={i} className={`rounded-xl border p-3.5 ${c.status === "published" ? "border-strong-dot/40 bg-strong-bg/40" : "border-line bg-surface"}`}>
                    <div className="flex items-start gap-2">
                      <span className={`mt-0.5 shrink-0 rounded-md px-1.5 py-0.5 text-[10px] font-semibold ${c.status === "published" ? "bg-strong-bg text-strong-fg" : "bg-trad-bg text-trad-fg"}`}>
                        {c.status === "published" ? "PUBLISHED" : "REJECTED"}
                      </span>
                      <div className="min-w-0 flex-1">
                        <p className="text-[13.5px] leading-snug">{c.statement}</p>
                        <p className="mt-1 border-l-2 border-line pl-2 text-[12px] italic text-muted">&ldquo;{c.quote}&rdquo;</p>
                        <div className="mt-1.5 flex flex-wrap items-center gap-x-2 gap-y-0.5 text-[11px] text-muted">
                          <span>{c.market}</span><span>·</span><span>{c.topic_domain?.replace(/_/g, " ")}</span>
                          {typeof c.entailment === "number" && <><span>·</span><span>entailment {Math.round(c.entailment * 100)}%</span></>}
                          {c.status === "published" && c.claimId && <><span>·</span><Link href={`/claim/${c.claimId}`} className="text-plum-700 hover:underline">view claim →</Link></>}
                        </div>
                        {c.status === "rejected" && (
                          <p className="mt-1.5 text-[12px] text-trad-fg"><strong>{c.reason}.</strong> <span className="text-muted">{c.detail}</span></p>
                        )}
                      </div>
                    </div>
                  </div>
                ))}
              </div>
            </div>
          ) : (
            <div className="card p-5 border-anec-dot/40">
              <p className="text-sm font-medium text-anec-fg">Couldn&apos;t ingest that.</p>
              <p className="mt-1 text-[13px] text-muted">{result.error}</p>
            </div>
          )
        )}

        {!result && !busy && (
          <div className="card p-8 text-center text-sm text-muted">
            Add a source on the left and press <strong>Ingest</strong>. You&apos;ll see every candidate claim and whether it passed the gates.
          </div>
        )}
      </div>
    </div>
  );
}

function Stat({ n, label, tone }: { n: number; label: string; tone?: "good" | "warn" }) {
  const c = tone === "good" ? "text-strong-fg" : tone === "warn" ? "text-trad-fg" : "text-ink";
  return (
    <div className="rounded-lg border border-line bg-canvas px-3 py-2">
      <div className={`text-lg font-semibold tabular-nums ${c}`}>{n}</div>
      <div className="text-[11px] text-muted">{label}</div>
    </div>
  );
}
