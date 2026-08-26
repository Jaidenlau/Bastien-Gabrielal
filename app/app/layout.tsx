import "./globals.css";
import type { Metadata } from "next";
import ChatWidget from "@/components/ChatWidget";
import SiteFooter from "@/components/SiteFooter";
import PWARegister from "@/components/PWARegister";
import Welcome from "@/components/Welcome";

export const metadata: Metadata = {
  metadataBase: new URL(process.env.NEXT_PUBLIC_SITE_URL || "https://bastien-gabrielal-production.up.railway.app"),
  title: {
    default: "Verified Knowledge Base · Pregnancy & Postpartum",
    template: "%s · Verified Knowledge Base",
  },
  description:
    "An evidence-rated, source-checked, market-aware reference for pregnancy and postpartum across the US, EU, Australia, Canada, Brazil and more. Every claim is verified against its source, not medical advice.",
  applicationName: "Verified Knowledge Base",
  openGraph: {
    title: "Verified Knowledge Base · Pregnancy & Postpartum",
    description:
      "Evidence-rated, source-checked, market-aware guidance across the US, EU, Australia, Canada, Brazil and more.",
    type: "website",
  },
};

export const viewport = {
  themeColor: "#7C3F62",
};

export default function RootLayout({ children }: { children: React.ReactNode }) {
  return (
    <html lang="en">
      <body>
        <a href="#main-content" className="skip-link">Skip to content</a>
        {/* Room for the fixed left rail on large screens (Nav renders it). */}
        <div className="lg:pl-56">
          <div id="main-content">{children}</div>
          <SiteFooter />
        </div>
        <ChatWidget />
        <PWARegister />
        <Welcome />
      </body>
    </html>
  );
}
