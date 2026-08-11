import Nav from "@/components/Nav";
import AuditView from "@/components/AuditView";
import { getReviewClaims, getRejectedCandidates } from "@/lib/data";

export const dynamic = "force-dynamic";
export const metadata = { title: "Verification audit" };

export default async function AuditPage() {
  const [claims, rejected] = await Promise.all([getReviewClaims(), getRejectedCandidates()]);
  return (
    <>
      <Nav />
      <AuditView claims={claims} rejected={rejected} />
    </>
  );
}
