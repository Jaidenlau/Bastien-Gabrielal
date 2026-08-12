import type { MetadataRoute } from "next";

export default function manifest(): MetadataRoute.Manifest {
  return {
    name: "Verified Knowledge Base · Pregnancy & Postpartum",
    short_name: "Verified KB",
    description: "An evidence-rated, source-checked, market-aware reference for pregnancy and postpartum.",
    start_url: "/",
    display: "standalone",
    background_color: "#FAF8F5",
    theme_color: "#7C3F62",
    icons: [
      { src: "/icon-192.png", sizes: "192x192", type: "image/png", purpose: "any" },
      { src: "/icon-512.png", sizes: "512x512", type: "image/png", purpose: "any" },
      { src: "/icon-512.png", sizes: "512x512", type: "image/png", purpose: "maskable" },
    ],
  };
}
