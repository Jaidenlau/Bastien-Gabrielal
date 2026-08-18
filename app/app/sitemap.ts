import type { MetadataRoute } from "next";

const BASE = process.env.NEXT_PUBLIC_SITE_URL || "https://bastien-gabrielal-production.up.railway.app";

export default function sitemap(): MetadataRoute.Sitemap {
  const routes = ["", "/database", "/journey", "/community", "/intelligence", "/compare", "/opportunities", "/competitors", "/week", "/warning-signs", "/glossary", "/review", "/about", "/methodology"];
  return routes.map((path) => ({
    url: `${BASE}${path}`,
    changeFrequency: "weekly",
    priority: path === "" ? 1 : 0.7,
  }));
}
