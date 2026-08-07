import { NextRequest, NextResponse } from "next/server";
import { LANGUAGES } from "@/lib/types";

export const runtime = "nodejs";
export const dynamic = "force-dynamic";

// Translate a batch of UI/content strings to a target language via Anthropic.
// English is the source of truth; this is machine translation for accessibility.
export async function POST(req: NextRequest) {
  const { texts, target } = (await req.json()) as { texts: string[]; target: string };
  if (!Array.isArray(texts) || !texts.length || !target) {
    return NextResponse.json({ error: "texts[] and target required" }, { status: 400 });
  }
  const lang = LANGUAGES.find((l) => l.code === target);
  if (!lang || target === "en") {
    return NextResponse.json({ translations: texts });
  }
  const key = process.env.ANTHROPIC_API_KEY;
  if (!key) {
    // No key → return originals so the app still works.
    return NextResponse.json({ translations: texts, untranslated: true });
  }

  const model = process.env.TRANSLATE_MODEL || process.env.VERIFIER_MODEL || "claude-sonnet-5";
  const sys =
    `You are a professional translator. Translate each string in the JSON array to ${lang.name} (${lang.native}). ` +
    "Preserve meaning, numbers, units and medical terms precisely. Keep any placeholders, arrows (→) and symbols. " +
    "Return ONLY a JSON array of the same length, in the same order, translated. No commentary.";
  try {
    const res = await fetch("https://api.anthropic.com/v1/messages", {
      method: "POST",
      headers: { "content-type": "application/json", "x-api-key": key, "anthropic-version": "2023-06-01" },
      body: JSON.stringify({
        model,
        max_tokens: 4000,
        system: sys,
        messages: [{ role: "user", content: JSON.stringify(texts) }],
      }),
    });
    if (!res.ok) return NextResponse.json({ translations: texts, untranslated: true });
    const data = await res.json();
    const out = (data.content || []).map((b: any) => (b.type === "text" ? b.text : "")).join("");
    const arr = JSON.parse(out.slice(out.indexOf("["), out.lastIndexOf("]") + 1));
    if (!Array.isArray(arr) || arr.length !== texts.length) {
      return NextResponse.json({ translations: texts, untranslated: true });
    }
    return NextResponse.json({ translations: arr });
  } catch {
    return NextResponse.json({ translations: texts, untranslated: true });
  }
}
