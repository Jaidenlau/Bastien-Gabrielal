import type { MetadataRoute } from "next";

const BASE = process.env.NEXT_PUBLIC_SITE_URL || "https://bastien-gabrielal-production.up.railway.app";

export default function sitemap(): MetadataRoute.Sitemap {
  // Public, consumer-facing routes only. The business/intelligence pages are
  // admin-gated, so they're intentionally left out of the sitemap.
  const routes = ["", "/database", "/journey", "/community", "/products", "/ingredients", "/week", "/warning-signs", "/review", "/about", "/methodology"];
  return routes.map((path) => ({
    url: `${BASE}${path}`,
    changeFrequency: "weekly",
    priority: path === "" ? 1 : 0.7,
  }));
}
