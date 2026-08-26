export type Market = "US" | "EU" | "AU" | "CA" | "BR" | "ID" | "PH" | "SA" | "CN";
export type EvidenceLevel = "strong_evidence" | "traditional_practice" | "anecdotal";

// Display order: US, China, EU, Australia (per product direction).
// The live/launching markets shown in toggles and the compare view. China is a
// valid code (existing data) but parked, so it's excluded from this set; see the
// Markets page for the full status.
export const MARKETS: { code: Market; label: string; flag: string }[] = [
  { code: "US", label: "United States", flag: "🇺🇸" },
  { code: "EU", label: "Europe", flag: "🇪🇺" },
  { code: "AU", label: "Australia", flag: "🇦🇺" },
  { code: "CA", label: "Canada", flag: "🇨🇦" },
  { code: "BR", label: "Brazil", flag: "🇧🇷" },
  { code: "ID", label: "Indonesia", flag: "🇮🇩" },
  { code: "PH", label: "Philippines", flag: "🇵🇭" },
  { code: "SA", label: "Saudi Arabia", flag: "🇸🇦" },
];

// Labels & flags for every valid code, including parked China, for lookups.
export const MARKET_LABELS: Record<string, string> = {
  US: "United States", EU: "Europe", AU: "Australia", CA: "Canada",
  BR: "Brazil", ID: "Indonesia", PH: "Philippines", SA: "Saudi Arabia", CN: "China",
};
export const MARKET_FLAGS: Record<string, string> = {
  US: "🇺🇸", EU: "🇪🇺", AU: "🇦🇺", CA: "🇨🇦", BR: "🇧🇷", ID: "🇮🇩", PH: "🇵🇭", SA: "🇸🇦", CN: "🇨🇳",
};

// Language options for the in-app translator (≈100 most widely used languages).
// English is the source of truth; others are machine-translated on demand.
export interface Lang { code: string; name: string; native: string }
export const LANGUAGES: Lang[] = [
  { code: "en", name: "English", native: "English" },
  { code: "zh", name: "Chinese (Simplified)", native: "简体中文" },
  { code: "zh-Hant", name: "Chinese (Traditional)", native: "繁體中文" },
  { code: "es", name: "Spanish", native: "Español" },
  { code: "hi", name: "Hindi", native: "हिन्दी" },
  { code: "ar", name: "Arabic", native: "العربية" },
  { code: "bn", name: "Bengali", native: "বাংলা" },
  { code: "pt", name: "Portuguese", native: "Português" },
  { code: "ru", name: "Russian", native: "Русский" },
  { code: "ja", name: "Japanese", native: "日本語" },
  { code: "pa", name: "Punjabi", native: "ਪੰਜਾਬੀ" },
  { code: "de", name: "German", native: "Deutsch" },
  { code: "jv", name: "Javanese", native: "Basa Jawa" },
  { code: "ko", name: "Korean", native: "한국어" },
  { code: "fr", name: "French", native: "Français" },
  { code: "te", name: "Telugu", native: "తెలుగు" },
  { code: "mr", name: "Marathi", native: "मराठी" },
  { code: "tr", name: "Turkish", native: "Türkçe" },
  { code: "ta", name: "Tamil", native: "தமிழ்" },
  { code: "vi", name: "Vietnamese", native: "Tiếng Việt" },
  { code: "ur", name: "Urdu", native: "اردو" },
  { code: "it", name: "Italian", native: "Italiano" },
  { code: "th", name: "Thai", native: "ไทย" },
  { code: "gu", name: "Gujarati", native: "ગુજરાતી" },
  { code: "pl", name: "Polish", native: "Polski" },
  { code: "uk", name: "Ukrainian", native: "Українська" },
  { code: "kn", name: "Kannada", native: "ಕನ್ನಡ" },
  { code: "ml", name: "Malayalam", native: "മലയാളം" },
  { code: "id", name: "Indonesian", native: "Bahasa Indonesia" },
  { code: "ms", name: "Malay", native: "Bahasa Melayu" },
  { code: "fa", name: "Persian", native: "فارسی" },
  { code: "nl", name: "Dutch", native: "Nederlands" },
  { code: "ha", name: "Hausa", native: "Hausa" },
  { code: "fil", name: "Filipino", native: "Filipino" },
  { code: "my", name: "Burmese", native: "မြန်မာ" },
  { code: "sw", name: "Swahili", native: "Kiswahili" },
  { code: "ro", name: "Romanian", native: "Română" },
  { code: "am", name: "Amharic", native: "አማርኛ" },
  { code: "or", name: "Odia", native: "ଓଡ଼ିଆ" },
  { code: "yo", name: "Yoruba", native: "Yorùbá" },
  { code: "az", name: "Azerbaijani", native: "Azərbaycan" },
  { code: "el", name: "Greek", native: "Ελληνικά" },
  { code: "cs", name: "Czech", native: "Čeština" },
  { code: "hu", name: "Hungarian", native: "Magyar" },
  { code: "sv", name: "Swedish", native: "Svenska" },
  { code: "he", name: "Hebrew", native: "עברית" },
  { code: "ig", name: "Igbo", native: "Igbo" },
  { code: "km", name: "Khmer", native: "ខ្មែរ" },
  { code: "si", name: "Sinhala", native: "සිංහල" },
  { code: "ne", name: "Nepali", native: "नेपाली" },
  { code: "sr", name: "Serbian", native: "Српски" },
  { code: "bg", name: "Bulgarian", native: "Български" },
  { code: "fi", name: "Finnish", native: "Suomi" },
  { code: "da", name: "Danish", native: "Dansk" },
  { code: "sk", name: "Slovak", native: "Slovenčina" },
  { code: "no", name: "Norwegian", native: "Norsk" },
  { code: "hr", name: "Croatian", native: "Hrvatski" },
  { code: "lo", name: "Lao", native: "ລາວ" },
  { code: "ka", name: "Georgian", native: "ქართული" },
  { code: "et", name: "Estonian", native: "Eesti" },
  { code: "lv", name: "Latvian", native: "Latviešu" },
  { code: "lt", name: "Lithuanian", native: "Lietuvių" },
  { code: "sl", name: "Slovenian", native: "Slovenščina" },
  { code: "uz", name: "Uzbek", native: "Oʻzbek" },
  { code: "kk", name: "Kazakh", native: "Қазақ" },
  { code: "af", name: "Afrikaans", native: "Afrikaans" },
  { code: "sq", name: "Albanian", native: "Shqip" },
  { code: "hy", name: "Armenian", native: "Հայերեն" },
  { code: "eu", name: "Basque", native: "Euskara" },
  { code: "be", name: "Belarusian", native: "Беларуская" },
  { code: "bs", name: "Bosnian", native: "Bosanski" },
  { code: "ca", name: "Catalan", native: "Català" },
  { code: "gl", name: "Galician", native: "Galego" },
  { code: "is", name: "Icelandic", native: "Íslenska" },
  { code: "ga", name: "Irish", native: "Gaeilge" },
  { code: "mk", name: "Macedonian", native: "Македонски" },
  { code: "mt", name: "Maltese", native: "Malti" },
  { code: "mn", name: "Mongolian", native: "Монгол" },
  { code: "ps", name: "Pashto", native: "پښتو" },
  { code: "sd", name: "Sindhi", native: "سنڌي" },
  { code: "so", name: "Somali", native: "Soomaali" },
  { code: "tg", name: "Tajik", native: "Тоҷикӣ" },
  { code: "tt", name: "Tatar", native: "Татар" },
  { code: "tk", name: "Turkmen", native: "Türkmen" },
  { code: "cy", name: "Welsh", native: "Cymraeg" },
  { code: "xh", name: "Xhosa", native: "isiXhosa" },
  { code: "zu", name: "Zulu", native: "isiZulu" },
  { code: "st", name: "Sesotho", native: "Sesotho" },
  { code: "sn", name: "Shona", native: "chiShona" },
  { code: "ny", name: "Chichewa", native: "Chichewa" },
  { code: "rw", name: "Kinyarwanda", native: "Kinyarwanda" },
  { code: "lb", name: "Luxembourgish", native: "Lëtzebuergesch" },
  { code: "fy", name: "Frisian", native: "Frysk" },
  { code: "haw", name: "Hawaiian", native: "ʻŌlelo Hawaiʻi" },
  { code: "mi", name: "Maori", native: "Te Reo Māori" },
  { code: "sm", name: "Samoan", native: "Gagana Samoa" },
  { code: "gd", name: "Scots Gaelic", native: "Gàidhlig" },
  { code: "co", name: "Corsican", native: "Corsu" },
  { code: "ku", name: "Kurdish", native: "Kurdî" },
  { code: "ky", name: "Kyrgyz", native: "Кыргызча" },
  { code: "la", name: "Latin", native: "Latina" },
  { code: "yi", name: "Yiddish", native: "ייִדיש" },
];

export const EVIDENCE: Record<EvidenceLevel, { label: string; tone: "strong" | "trad" | "anec" }> = {
  strong_evidence: { label: "Strong evidence", tone: "strong" },
  traditional_practice: { label: "Traditional practice", tone: "trad" },
  anecdotal: { label: "Anecdotal", tone: "anec" },
};

// The combined cross-market view is the default lens. A single market is a drill-down.
export type MarketView = "combined" | Market;

export function isMarket(v: string | undefined | null): v is Market {
  return !!v && v in MARKET_LABELS;
}

export function marketLabel(code: Market): string {
  return MARKET_LABELS[code] ?? code;
}

// Human labels for the topic taxonomy (the axis the combined view synthesises along).
export const TOPIC_LABELS: Record<string, { label: string }> = {
  physical: { label: "Physical recovery" },
  hormonal: { label: "Hormonal" },
  nutritional: { label: "Nutrition" },
  emotional_mental: { label: "Emotional & mental health" },
  medical_clinical: { label: "Clinical & warning signs" },
  social_support: { label: "Care culture & support" },
};

export function topicLabel(code: string): string {
  return TOPIC_LABELS[code]?.label ?? code.replace(/_/g, " ");
}

export const LIFE_STAGES: { code: string; label: string; group: "Pregnancy" | "Postpartum" }[] = [
  { code: "pregnancy_t1", label: "First trimester", group: "Pregnancy" },
  { code: "pregnancy_t2", label: "Second trimester", group: "Pregnancy" },
  { code: "pregnancy_t3", label: "Third trimester", group: "Pregnancy" },
  { code: "postpartum_early", label: "Early recovery (0–6 wks)", group: "Postpartum" },
  { code: "postpartum_months_1_3", label: "Months 1–3", group: "Postpartum" },
  { code: "postpartum_months_4_12", label: "Months 4–12", group: "Postpartum" },
];

export function stageLabel(code: string): string {
  return LIFE_STAGES.find((s) => s.code === code)?.label ?? code;
}

export interface Claim {
  id: string;
  statement: string;
  title?: string | null;
  life_stage: string;
  market: Market;
  topic_domain: string;
  evidence_level: EvidenceLevel;
  confidence_note: string | null;
  status: string;
  reviewer: string | null;
  review_date: string | null;
  // Automated verification verdict (set by the pipeline, no human step)
  grounded?: boolean;
  entailment_confidence?: number | null;
  corroboration_count?: number;
  verifier_model?: string | null;
  verified_at?: string | null;
  sources?: SourceRef[];
}

export interface SourceRef {
  publisher: string | null;
  title: string;
  url: string | null;
  relation: string;
  published_date: string | null;
  excerpt?: string | null;
  checked_on?: string | null;
  grounded?: boolean;
}

export interface JourneyStage {
  id: string;
  life_stage: string;
  market: Market;
  title: string;
  overview: string | null;
  physical: string | null;
  emotional: string | null;
  claim_count?: number;
}

export interface Competitor {
  id: string;
  company: string;
  markets: Market[];
  categories: string[];
  positioning: string | null;
  claims_made: string | null;
  evidence_check: string | null;
}
