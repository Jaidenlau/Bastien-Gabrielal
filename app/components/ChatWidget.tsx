"use client";

import { useState, useRef, useEffect, useCallback } from "react";
import { usePathname } from "next/navigation";
import { MARKETS, Market } from "@/lib/types";
import AnswerText from "./AnswerText";

type Mode = "verified" | "both" | "community";
interface CommunityBlock { text: string; sources?: any[] }
interface Msg { role: "user" | "assistant"; text: string; sources?: any[]; image?: string; mode?: Mode; community?: CommunityBlock }
interface SessionRow { id: string; title: string | null; updated_at: string }

const SUGGESTIONS: Record<Mode, string[]> = {
  verified: [
    "How does postpartum recovery differ between the US and China?",
    "What are the warning signs after birth?",
    "When is folic acid recommended?",
  ],
  both: [
    "Is it safe to sleep on my back in the third trimester?",
    "What helps with morning sickness?",
    "Do I really need to avoid all caffeine?",
  ],
  community: [
    "What do parents say about inducing labour naturally?",
    "What's the talk around 坐月子 confinement?",
    "Is postpartum hair loss something people worry about?",
  ],
};

function fmtDate(s: string) {
  try { return new Date(s).toLocaleDateString(undefined, { month: "short", day: "numeric" }); } catch { return ""; }
}

// Optional personalization: the person's current stage, remembered on the device
// and sent with each question so answers prioritise what's relevant to them.
const STAGES: { code: string; label: string }[] = [
  { code: "", label: "My stage (optional)" },
  { code: "preconception", label: "Trying to conceive" },
  { code: "pregnancy_t1", label: "First trimester" },
  { code: "pregnancy_t2", label: "Second trimester" },
  { code: "pregnancy_t3", label: "Third trimester" },
  { code: "postpartum_early", label: "Just had my baby (0–6 wks)" },
  { code: "postpartum_months_1_3", label: "Postpartum, months 1–3" },
  { code: "postpartum_months_4_12", label: "Postpartum, months 4–12" },
];

// Colour a community source chip by its evidence verdict (same language as /community).
function verdictClass(v: string): string {
  switch (v) {
    case "supported": return "bg-strong-bg text-strong-fg";
    case "mixed": return "bg-trad-bg text-trad-fg";
    case "contradicted": return "bg-anec-bg text-anec-fg";
    default: return "bg-canvas border border-line text-muted";
  }
}

// [n] citation → link resolvers, so the little chips in the prose jump to the source.
const claimCite = (sources?: any[]) => (n: number) => {
  const s = sources?.[n - 1];
  return s?.id ? `/claim/${s.id}` : null;
};
const communityCite = (sources?: any[]) => (n: number) => {
  const s = sources?.[n - 1];
  if (!s) return null;
  return s.linked_claim_id ? `/claim/${s.linked_claim_id}` : "/community";
};

// The numbered source list under a verified answer.
function ClaimSources({ sources }: { sources?: any[] }) {
  if (!sources?.length) return null;
  return (
    <div className="mt-2 border-t border-line pt-2 text-[11px] text-muted space-y-1">
      {sources.map((s: any, j: number) => (
        <a key={j} href={`/claim/${s.id}`} className="flex gap-1.5 hover:text-plum-700">
          <span className="shrink-0 font-semibold text-plum-400">{j + 1}</span>
          <span><span className="text-ink">{s.market}</span> · {s.evidence_level?.replace("_", " ")} · {s.sources?.map((x: any) => x.publisher).join(", ")}</span>
        </a>
      ))}
    </div>
  );
}

// The numbered source list under a community answer, each with its evidence verdict.
function CommunitySources({ sources }: { sources?: any[] }) {
  if (!sources?.length) return null;
  return (
    <div className="mt-2 border-t border-line pt-2 text-[11px] text-muted space-y-1">
      {sources.map((s: any, j: number) => (
        <a key={j} href={s.linked_claim_id ? `/claim/${s.linked_claim_id}` : "/community"} className="flex gap-1.5 hover:text-plum-700">
          <span className="shrink-0 font-semibold text-plum-400">{j + 1}</span>
          <span>
            <span className={`mr-1 rounded px-1 py-px text-[9px] font-medium ${verdictClass(s.verdict)}`}>{s.verdict}</span>
            <span className="text-ink">{s.market || "All"}</span> · {(s.platforms || []).slice(0, 3).join(", ")}
          </span>
        </a>
      ))}
    </div>
  );
}

// Downscale an attached image to Anthropic's optimal max dimension and re-encode
// as JPEG, so uploads stay small and vision tokens don't balloon. Runs entirely
// in the browser; nothing leaves the device until the message is sent.
async function fileToDataUrl(file: File): Promise<string> {
  const MAX = 1568;
  try {
    const bitmap = await createImageBitmap(file);
    let { width, height } = bitmap;
    if (width > MAX || height > MAX) {
      const r = Math.min(MAX / width, MAX / height);
      width = Math.round(width * r);
      height = Math.round(height * r);
    }
    const canvas = document.createElement("canvas");
    canvas.width = width;
    canvas.height = height;
    const ctx = canvas.getContext("2d");
    if (!ctx) throw new Error("no ctx");
    ctx.drawImage(bitmap, 0, 0, width, height);
    return canvas.toDataURL("image/jpeg", 0.85);
  } catch {
    // Fallback: read as-is (e.g. HEIC that createImageBitmap can't decode).
    return await new Promise((resolve, reject) => {
      const fr = new FileReader();
      fr.onload = () => resolve(String(fr.result));
      fr.onerror = reject;
      fr.readAsDataURL(file);
    });
  }
}

export default function ChatWidget() {
  const pathname = usePathname();
  const [open, setOpen] = useState(false);
  const [big, setBig] = useState(false);
  const [messages, setMessages] = useState<Msg[]>([]);
  const [input, setInput] = useState("");
  const [markets, setMarkets] = useState<Market[]>([]);
  const [loading, setLoading] = useState(false);
  const [authed, setAuthed] = useState<boolean>(false);
  const [sessions, setSessions] = useState<SessionRow[]>([]);
  const [sessionId, setSessionId] = useState<string | null>(null);
  const [view, setView] = useState<"chat" | "history">("chat");
  const [image, setImage] = useState<string | null>(null); // data URL of a pending attachment
  const [imgBusy, setImgBusy] = useState(false);
  const [mode, setMode] = useState<Mode>("verified"); // verified KB vs "what parents say"
  const [stage, setStage] = useState(""); // personalization: the user's current stage

  // Remember the chosen stage on the device.
  useEffect(() => { try { setStage(localStorage.getItem("whkb_stage") || ""); } catch {} }, []);
  function pickStage(s: string) { setStage(s); try { s ? localStorage.setItem("whkb_stage", s) : localStorage.removeItem("whkb_stage"); } catch {} }
  const fileRef = useRef<HTMLInputElement | null>(null);
  const scroller = useRef<HTMLDivElement | null>(null);
  const sendRef = useRef<(t: string) => void>(() => {});

  useEffect(() => {
    scroller.current?.scrollTo({ top: scroller.current.scrollHeight, behavior: "smooth" });
  }, [messages, loading]);

  // Load auth state + saved conversations. Called on open and after each turn.
  const refreshHistory = useCallback(async () => {
    try {
      const r = await fetch("/api/chat/history");
      const d = await r.json();
      setAuthed(!!d.authed);
      setSessions(Array.isArray(d.sessions) ? d.sessions : []);
    } catch { /* stays anonymous */ }
  }, []);

  useEffect(() => { if (open) refreshHistory(); }, [open, refreshHistory]);

  // Search boxes dispatch `whkb:ask` — open the assistant and answer here.
  useEffect(() => {
    const onAsk = (e: Event) => {
      const query = (e as CustomEvent).detail?.q as string | undefined;
      setOpen(true);
      setView("chat");
      if (query) sendRef.current(query);
    };
    window.addEventListener("whkb:ask", onAsk);
    return () => window.removeEventListener("whkb:ask", onAsk);
  }, []);

  if (pathname?.startsWith("/login")) return null;

  async function pickImage(file: File | undefined) {
    if (!file) return;
    if (!file.type.startsWith("image/")) return;
    if (file.size > 12 * 1024 * 1024) { // 12MB raw cap; downscale shrinks it further
      setMessages((m) => [...m, { role: "assistant", text: "That image is too large — please attach one under 12 MB." }]);
      return;
    }
    setImgBusy(true);
    try { setImage(await fileToDataUrl(file)); } catch { /* ignore */ } finally { setImgBusy(false); }
  }

  async function send(text: string) {
    const img = image;
    if ((!text.trim() && !img) || loading) return;
    // A photo is always a verified-KB question (community mode has no image path).
    const turnMode: Mode = img ? "verified" : mode;
    setView("chat");
    setMessages((m) => [...m, { role: "user", text, image: img ?? undefined, mode: turnMode }]);
    setInput("");
    setImage(null);
    setLoading(true);
    try {
      const r = await fetch("/api/chat", {
        method: "POST",
        headers: { "Content-Type": "application/json" },
        body: JSON.stringify({ query: text, markets, sessionId, image: img, mode: turnMode, stage: turnMode === "verified" ? stage : undefined }),
      });
      const data = await r.json();
      const community: CommunityBlock | undefined = data.community
        ? { text: data.community.answer, sources: data.community.sources }
        : undefined;
      setMessages((m) => [...m, { role: "assistant", text: data.answer, sources: data.sources, mode: turnMode, community }]);
      if (data.sessionId) { setSessionId(data.sessionId); refreshHistory(); }
    } catch {
      setMessages((m) => [...m, { role: "assistant", text: "Something went wrong reaching the knowledge base." }]);
    } finally {
      setLoading(false);
    }
  }
  sendRef.current = send;

  async function openSession(id: string) {
    setView("chat");
    setLoading(true);
    try {
      const r = await fetch(`/api/chat/history?id=${id}`);
      const d = await r.json();
      const msgs: Msg[] = (d.messages || []).map((m: any) => ({ role: m.role, text: m.content, sources: m.sources }));
      setMessages(msgs);
      setSessionId(id);
    } catch { /* ignore */ } finally { setLoading(false); }
  }

  function newChat() {
    setMessages([]);
    setSessionId(null);
    setView("chat");
  }

  return (
    <div data-no-translate className="fixed bottom-5 right-5 z-40 print:hidden">
      {open && (
        <div
          className={`mb-3 flex flex-col overflow-hidden rounded-2xl border border-line bg-surface shadow-card ${
            big ? "h-[80vh] w-[min(92vw,560px)]" : "h-[70vh] w-[min(92vw,380px)]"
          }`}
        >
          {/* header */}
          <div className="flex items-center justify-between gap-2 bg-gradient-to-r from-plum-600 to-plum-700 px-4 py-3 text-white">
            <div className="flex items-center gap-2 min-w-0">
              <span className="grid h-7 w-7 shrink-0 place-items-center rounded-lg bg-white/20 font-serif">V</span>
              <div className="leading-tight min-w-0">
                <div className="text-sm font-semibold truncate">{mode === "community" ? "What parents say" : mode === "both" ? "Evidence + the conversation" : "Ask the knowledge base"}</div>
                <div className="text-[10px] text-white/80 truncate">{mode === "community" ? "Forum & social themes, evidence-checked" : mode === "both" ? "Verified answer and what parents say, together" : "Answers only from verified sources"}</div>
              </div>
            </div>
            <div className="flex items-center gap-0.5">
              {authed && (
                <>
                  <button onClick={newChat} title="New chat" aria-label="New chat" className="rounded-md px-1.5 py-1 hover:bg-white/15">
                    <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round"><path d="M12 5v14M5 12h14" /></svg>
                  </button>
                  <button onClick={() => setView(view === "history" ? "chat" : "history")} title="History" aria-label="History"
                    className={`rounded-md px-1.5 py-1 hover:bg-white/15 ${view === "history" ? "bg-white/20" : ""}`}>
                    <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><circle cx="12" cy="12" r="9" /><path d="M12 7v5l3 2" /></svg>
                  </button>
                </>
              )}
              <button onClick={() => setBig(!big)} title={big ? "Shrink" : "Expand"} aria-label="Resize" className="rounded-md px-1.5 py-1 hover:bg-white/15">
                {big ? "⤡" : "⤢"}
              </button>
              <button onClick={() => setOpen(false)} title="Close" aria-label="Close" className="rounded-md px-2 py-1 hover:bg-white/15">✕</button>
            </div>
          </div>

          {/* HISTORY VIEW */}
          {view === "history" ? (
            <div className="flex-1 overflow-y-auto px-3 py-3 bg-canvas">
              <div className="mb-2 flex items-center justify-between">
                <p className="text-xs font-semibold uppercase tracking-wide text-muted">Your conversations</p>
                <button onClick={newChat} className="text-xs font-medium text-plum-700 hover:underline">+ New chat</button>
              </div>
              {sessions.length === 0 ? (
                <p className="text-sm text-muted mt-4">No saved chats yet. Ask something and it&apos;ll appear here.</p>
              ) : (
                <div className="space-y-1.5">
                  {sessions.map((s) => (
                    <button key={s.id} onClick={() => openSession(s.id)}
                      className={`flex w-full items-center justify-between gap-2 rounded-xl border px-3 py-2.5 text-left transition-colors ${
                        s.id === sessionId ? "border-plum-400 bg-plum-50" : "border-line bg-surface hover:border-plum-300"
                      }`}>
                      <span className="min-w-0 truncate text-sm text-ink">{s.title || "Untitled chat"}</span>
                      <span className="shrink-0 text-[10px] text-muted">{fmtDate(s.updated_at)}</span>
                    </button>
                  ))}
                </div>
              )}
            </div>
          ) : (
            /* CHAT VIEW */
            <div ref={scroller} className="flex-1 overflow-y-auto px-3 py-3 bg-canvas">
              {messages.length === 0 && (
                <div className="mt-2">
                  <p className="text-sm text-muted mb-2">
                    {mode === "community"
                      ? "Ask what parents are saying — I'll show the talk and the evidence check."
                      : mode === "both"
                      ? "Ask anything — you'll get the verified answer and what parents say, side by side."
                      : "Ask about any stage, market or claim."}
                  </p>
                  <div className="flex flex-col gap-1.5">
                    {SUGGESTIONS[mode].map((s) => (
                      <button key={s} onClick={() => send(s)} className="chip text-left text-xs py-1.5">{s}</button>
                    ))}
                  </div>
                  {!authed && (
                    <p className="mt-4 rounded-lg bg-plum-50 px-3 py-2 text-[11px] text-plum-700">
                      <a href="/login" className="font-medium underline">Log in</a> to save your chats and revisit them later.
                    </p>
                  )}
                </div>
              )}
              <div className="space-y-3">
                {messages.map((m, i) => (
                  <div key={i} className={m.role === "user" ? "flex justify-end" : ""}>
                    {m.role === "user" ? (
                      <div className="max-w-[85%] space-y-1.5">
                        {m.image && (
                          // eslint-disable-next-line @next/next/no-img-element
                          <img src={m.image} alt="Attached" className="ml-auto block max-h-52 rounded-2xl border border-line object-cover" />
                        )}
                        {m.text && <div className="ml-auto w-fit rounded-2xl bg-plum-600 text-white px-3.5 py-2 text-sm">{m.text}</div>}
                      </div>
                    ) : (
                      <div className="rounded-2xl bg-surface border border-line px-3.5 py-2.5 max-w-[92%] text-sm">
                        {m.mode === "both" ? (
                          <div className="space-y-3">
                            <section>
                              <div className="mb-1.5 inline-flex items-center gap-1 rounded-md bg-strong-bg px-1.5 py-0.5 text-[10px] font-semibold text-strong-fg">✓ Verified</div>
                              <AnswerText text={m.text} cite={claimCite(m.sources)} />
                              <ClaimSources sources={m.sources} />
                            </section>
                            {m.community && (
                              <section className="border-t border-line pt-3">
                                <div className="mb-1.5 inline-flex items-center gap-1 rounded-md bg-plum-50 px-1.5 py-0.5 text-[10px] font-semibold text-plum-700">💬 What parents say · evidence-checked</div>
                                <AnswerText text={m.community.text} cite={communityCite(m.community.sources)} />
                                <CommunitySources sources={m.community.sources} />
                              </section>
                            )}
                          </div>
                        ) : m.mode === "community" ? (
                          <>
                            <div className="mb-1.5 inline-flex items-center gap-1 rounded-md bg-plum-50 px-1.5 py-0.5 text-[10px] font-medium text-plum-700">Community voice · evidence-checked</div>
                            <AnswerText text={m.text} cite={communityCite(m.sources)} />
                            <CommunitySources sources={m.sources} />
                          </>
                        ) : (
                          <>
                            <AnswerText text={m.text} cite={claimCite(m.sources)} />
                            <ClaimSources sources={m.sources} />
                          </>
                        )}
                      </div>
                    )}
                  </div>
                ))}
                {loading && <div className="text-xs text-muted animate-pulse">{mode === "community" ? "Reading what parents say…" : mode === "both" ? "Checking the evidence and the conversation…" : "Searching the knowledge base…"}</div>}
              </div>
            </div>
          )}

          {/* market filter + input */}
          {view === "chat" && (
            <div className="border-t border-line px-3 py-2.5 bg-surface">
              {/* mode: verified KB vs "what parents say" */}
              <div className="mb-2 flex items-center gap-1 rounded-lg bg-canvas p-0.5">
                {([["verified", "Verified"], ["both", "Both"], ["community", "Parents"]] as const).map(([val, label]) => (
                  <button
                    key={val}
                    onClick={() => setMode(val)}
                    title={val === "verified" ? "Verified answer only" : val === "both" ? "Verified answer + what parents say" : "What parents say (evidence-checked)"}
                    className={`flex-1 rounded-md px-2 py-1 text-[11px] font-medium transition-all duration-200 ${
                      mode === val ? "bg-plum-600 text-white shadow-sm" : "text-muted hover:text-ink"
                    }`}
                  >
                    {label}
                  </button>
                ))}
              </div>
              <div className="flex flex-wrap items-center gap-1 mb-2">
                {MARKETS.map((m) => (
                  <button
                    key={m.code}
                    onClick={() => setMarkets((s) => (s.includes(m.code) ? s.filter((x) => x !== m.code) : [...s, m.code]))}
                    className={`chip py-0.5 px-2 text-[11px] ${markets.includes(m.code) ? "chip-active" : ""}`}
                  >
                    {m.flag} {m.code}
                  </button>
                ))}
                {mode !== "community" && (
                  <select
                    value={stage}
                    onChange={(e) => pickStage(e.target.value)}
                    title="Personalise answers to your stage"
                    className={`ml-auto rounded-full border px-2 py-0.5 text-[11px] outline-none ${stage ? "border-plum-400 bg-plum-50 text-plum-700" : "border-line bg-canvas text-muted"}`}
                  >
                    {STAGES.map((s) => <option key={s.code} value={s.code}>{s.label}</option>)}
                  </select>
                )}
              </div>
              {(image || imgBusy) && (
                <div className="mb-2 flex items-center gap-2 rounded-xl border border-line bg-canvas px-2 py-1.5">
                  {imgBusy ? (
                    <span className="text-[11px] text-muted animate-pulse">Preparing image…</span>
                  ) : (
                    <>
                      {/* eslint-disable-next-line @next/next/no-img-element */}
                      <img src={image!} alt="Attachment preview" className="h-9 w-9 shrink-0 rounded-lg border border-line object-cover" />
                      <span className="min-w-0 flex-1 truncate text-[11px] text-muted">Image attached — add a question or send as-is.</span>
                      <button onClick={() => setImage(null)} aria-label="Remove image" className="shrink-0 rounded-md px-1.5 py-0.5 text-xs text-muted hover:bg-line/50 hover:text-ink">✕</button>
                    </>
                  )}
                </div>
              )}
              <form onSubmit={(e) => { e.preventDefault(); send(input); }} className="flex items-center gap-2">
                <input
                  ref={fileRef}
                  type="file"
                  accept="image/*"
                  className="hidden"
                  onChange={(e) => { pickImage(e.target.files?.[0]); e.target.value = ""; }}
                />
                {mode !== "community" && (
                  <button
                    type="button"
                    onClick={() => fileRef.current?.click()}
                    disabled={loading || imgBusy}
                    title="Attach a photo (label, document, product)"
                    aria-label="Attach a photo"
                    className="shrink-0 rounded-xl border border-line px-2.5 py-2 text-muted hover:border-plum-400 hover:text-plum-700 disabled:opacity-50"
                  >
                    <svg width="16" height="16" viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2" strokeLinecap="round" strokeLinejoin="round"><path d="M21.44 11.05l-9.19 9.19a6 6 0 0 1-8.49-8.49l9.19-9.19a4 4 0 0 1 5.66 5.66l-9.2 9.19a2 2 0 0 1-2.83-2.83l8.49-8.48" /></svg>
                  </button>
                )}
                <input
                  value={input}
                  onChange={(e) => setInput(e.target.value)}
                  placeholder={mode === "community" ? "Ask what parents say…" : image ? "Add a question (optional)…" : "Ask a question…"}
                  className="flex-1 rounded-xl border border-line bg-canvas px-3 py-2 text-sm outline-none focus:border-plum-400"
                />
                <button type="submit" disabled={loading || imgBusy} className="btn-primary px-3 py-2 text-sm" aria-label="Send">↑</button>
              </form>
              <p className="mt-1.5 text-center text-[10px] text-muted">
                {mode === "community"
                  ? "What people say on forums & social — checked against the evidence · not medical advice"
                  : mode === "both"
                  ? "Verified evidence and community talk, kept separate · not medical advice"
                  : "Answers only from verified sources · not medical advice"}
              </p>
            </div>
          )}
        </div>
      )}

      {/* launcher */}
      <button
        onClick={() => setOpen(!open)}
        aria-label={open ? "Close assistant" : "Open assistant"}
        className="ml-auto flex items-center gap-2 rounded-full bg-plum-600 text-white pl-4 pr-5 py-3 shadow-card hover:bg-plum-700 transition-colors"
      >
        <span className="text-lg leading-none">{open ? "✕" : "💬"}</span>
        {!open && <span className="text-sm font-medium">Ask</span>}
      </button>
    </div>
  );
}
