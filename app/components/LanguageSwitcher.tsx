"use client";

import { useEffect, useRef, useState } from "react";
import { LANGUAGES } from "@/lib/types";

const LS_KEY = "whkb_lang";

export default function LanguageSwitcher() {
  const [lang, setLang] = useState("en");
  const [busy, setBusy] = useState(false);
  const originals = useRef(new Map<Text, string>());
  const observer = useRef<MutationObserver | null>(null);

  // --- helpers ---------------------------------------------------------------
  function collectTextNodes(): Text[] {
    const walker = document.createTreeWalker(document.body, NodeFilter.SHOW_TEXT, {
      acceptNode(node) {
        const t = node.nodeValue || "";
        if (!t.trim() || t.trim().length < 2) return NodeFilter.FILTER_REJECT;
        const p = node.parentElement;
        if (!p) return NodeFilter.FILTER_REJECT;
        const tag = p.tagName;
        if (tag === "SCRIPT" || tag === "STYLE" || tag === "NOSCRIPT") return NodeFilter.FILTER_REJECT;
        if (p.closest("[data-no-translate]")) return NodeFilter.FILTER_REJECT;
        if (/^[\s\d.,%→·•|/–—-]+$/.test(t)) return NodeFilter.FILTER_REJECT; // pure symbols/numbers
        return NodeFilter.FILTER_ACCEPT;
      },
    });
    const nodes: Text[] = [];
    let n: Node | null;
    while ((n = walker.nextNode())) nodes.push(n as Text);
    return nodes;
  }

  function cacheFor(code: string): Record<string, string> {
    try {
      return JSON.parse(localStorage.getItem(`whkb_tr_${code}`) || "{}");
    } catch {
      return {};
    }
  }
  function saveCache(code: string, c: Record<string, string>) {
    try {
      localStorage.setItem(`whkb_tr_${code}`, JSON.stringify(c));
    } catch {}
  }

  async function translateTo(code: string) {
    if (code === "en") return restore();
    setBusy(true);
    const nodes = collectTextNodes();
    for (const node of nodes) if (!originals.current.has(node)) originals.current.set(node, node.nodeValue || "");

    const cache = cacheFor(code);
    const sources = Array.from(new Set(nodes.map((n) => (originals.current.get(n) || "").trim()).filter(Boolean)));
    const missing = sources.filter((s) => !(s in cache));

    for (let i = 0; i < missing.length; i += 60) {
      const batch = missing.slice(i, i + 60);
      try {
        const res = await fetch("/api/translate", {
          method: "POST",
          headers: { "content-type": "application/json" },
          body: JSON.stringify({ texts: batch, target: code }),
        });
        const { translations } = await res.json();
        batch.forEach((src, j) => (cache[src] = translations?.[j] ?? src));
      } catch {
        batch.forEach((src) => (cache[src] = src));
      }
    }
    saveCache(code, cache);

    for (const node of nodes) {
      const orig = originals.current.get(node) || "";
      const key = orig.trim();
      if (!key || !(key in cache)) continue;
      node.nodeValue = orig.replace(key, cache[key]);
    }
    setBusy(false);
  }

  function restore() {
    originals.current.forEach((v, node) => {
      try {
        node.nodeValue = v;
      } catch {}
    });
  }

  function attachObserver(code: string) {
    observer.current?.disconnect();
    if (code === "en") return;
    let timer: any;
    observer.current = new MutationObserver(() => {
      clearTimeout(timer);
      timer = setTimeout(() => translateTo(code), 350);
    });
    observer.current.observe(document.body, { childList: true, subtree: true });
  }

  // --- lifecycle -------------------------------------------------------------
  useEffect(() => {
    const saved = localStorage.getItem(LS_KEY) || "en";
    if (saved !== "en") {
      setLang(saved);
      translateTo(saved).then(() => attachObserver(saved));
    }
    // eslint-disable-next-line react-hooks/exhaustive-deps
  }, []);

  function onChange(code: string) {
    setLang(code);
    localStorage.setItem(LS_KEY, code);
    if (code === "en") {
      observer.current?.disconnect();
      restore();
    } else {
      translateTo(code).then(() => attachObserver(code));
    }
  }

  return (
    <div className="relative" data-no-translate>
      <select
        value={lang}
        onChange={(e) => onChange(e.target.value)}
        aria-label="Language"
        className="appearance-none rounded-lg border border-line bg-surface pl-7 pr-6 py-1.5 text-sm text-ink hover:border-plum-400 cursor-pointer focus:outline-none"
      >
        {LANGUAGES.map((l) => (
          <option key={l.code} value={l.code}>
            {l.native}
          </option>
        ))}
      </select>
      <span className="pointer-events-none absolute left-2 top-1/2 -translate-y-1/2 text-xs">
        {busy ? "⏳" : "🌐"}
      </span>
      <span className="pointer-events-none absolute right-2 top-1/2 -translate-y-1/2 text-[10px] text-muted">▾</span>
    </div>
  );
}
