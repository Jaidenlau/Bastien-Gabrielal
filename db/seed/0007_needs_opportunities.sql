-- =============================================================================
-- 0007_needs_opportunities.sql — Section C: Needs-to-Solutions / Opportunity map
-- =============================================================================
-- Turns the journey into a market map: for each stage/market, what's NEEDED, what
-- SOLUTIONS exist, where they FALL SHORT, how big the gap is, and the whitespace
-- nobody addresses well. Serves both lenses — strategic (for the business) and
-- consumer (what exists to help). Additive + idempotent.
-- =============================================================================
begin;

-- Enrich the needs model (idempotent).
alter table needs add column if not exists gap_severity   text;   -- high | medium | low
alter table needs add column if not exists opportunity_note text;  -- the strategic "where to build"
alter table needs add column if not exists demand_note     text;   -- how common / who it affects
alter table needs add column if not exists topic_domain    text;

-- Enrich the 7 existing needs with severity + opportunity framing.
update needs set gap_severity='medium', demand_note='Near-universal among new mothers in China',
  opportunity_note='A clinically-vetted premium confinement offering that keeps the tradition but adds evidence-based safety.'
  where id='d0000000-0000-0000-0000-000000000001';
update needs set gap_severity='high', demand_note='Every birth; the highest-stakes window',
  opportunity_note='An evidence-rated recovery kit bundled with clear, sourced warning-sign guidance — trust as the differentiator.'
  where id='d0000000-0000-0000-0000-000000000002';
update needs set gap_severity='medium', demand_note='Most pregnancies; huge supplement market',
  opportunity_note='Trimester-specific, genuinely evidence-rated nutrition (not marketing dosing).'
  where id='d1000000-0000-0000-0000-000000000001';
update needs set gap_severity='high', demand_note='Third-trimester; a major anxiety point',
  opportunity_note='Movement-awareness guidance tied into local clinical escalation pathways.'
  where id='d1000000-0000-0000-0000-000000000002';
update needs set gap_severity='medium', demand_note='Most postpartum mothers',
  opportunity_note='Lactation + pelvic-floor recovery support that separates evidence from product marketing.'
  where id='d1000000-0000-0000-0000-000000000003';
update needs set gap_severity='high', demand_note='Mainstream in China',
  opportunity_note='Integrate clinical warning-sign safety into the confinement experience — nobody does this well.'
  where id='d1000000-0000-0000-0000-000000000004';
update needs set gap_severity='high', demand_note='>1 in 10 mothers; often missed',
  opportunity_note='A screening-to-support pathway with real follow-through, not just a questionnaire.'
  where id='d1000000-0000-0000-0000-000000000005';

-- New needs filling the rest of the journey (all markets, mixed severity).
insert into needs (id, life_stage, market, topic_domain, need_description, existing_solutions, gap_analysis, gap_severity, opportunity_note, demand_note) values
('d2000000-0000-0000-0000-000000000001', 'pregnancy_t1', 'EU', 'medical_clinical',
 'Managing nausea/vomiting in early pregnancy — including severe cases (hyperemesis).',
 'OTC remedies, ginger, anti-sickness medication, tracking apps.',
 'Little evidence-rated self-help guidance; hyperemesis is under-supported and isolating.',
 'high', 'Evidence-rated nausea guidance plus a real support pathway for hyperemesis.', 'Affects the majority of pregnancies'),
('d2000000-0000-0000-0000-000000000002', 'pregnancy_t1', 'CN', 'nutritional',
 'Reconciling traditional "hot/cold" dietary advice with clinical nutrition.',
 'Family guidance, TCM practitioners, consumer apps (Meiyou, Babytree).',
 'Conflicting advice with no trusted source that reconciles tradition and evidence.',
 'high', 'An evidence-reconciled Chinese pregnancy-nutrition guide that respects tradition without endorsing myths.', 'Widespread in China'),
('d2000000-0000-0000-0000-000000000003', 'pregnancy_t2', 'EU', 'medical_clinical',
 'Understanding scan and screening results without unnecessary anxiety.',
 'Clinic explanations, pregnancy apps, forums.',
 'Jargon-heavy, inconsistent explanation; anxiety fills the gaps.',
 'medium', 'Plain-language, sourced explainers for each scan/screen, market-aware.', 'Every monitored pregnancy'),
('d2000000-0000-0000-0000-000000000004', 'postpartum_months_1_3', 'US', 'medical_clinical',
 'Ongoing "fourth trimester" care beyond the early weeks.',
 'The ACOG comprehensive postpartum visit, some telehealth.',
 'Care attention drops off after birth; the fourth trimester is badly underserved.',
 'high', 'A structured fourth-trimester program (recovery, mental health, feeding) with real continuity.', 'Every postpartum mother'),
('d2000000-0000-0000-0000-000000000005', 'postpartum_early', 'AU', 'physical',
 'Practical postpartum physical-recovery support.',
 'Physiotherapists, government info, reproductive-care brands (Kin Fertility).',
 'Fragmented; access and cost vary; little joined-up guidance.',
 'medium', 'Guided, evidence-based physical recovery accessible from home.', 'Every birth'),
('d2000000-0000-0000-0000-000000000006', 'postpartum_months_4_12', 'EU', 'nutritional',
 'Trustworthy guidance on weaning / introducing solids.',
 'Government leaflets, brand content, apps.',
 'Conflicting advice (timing, method); little that is both evidence-based and practical.',
 'medium', 'A clear, sourced weaning companion — currently no strong, trusted player.', 'Every baby around 6 months'),
('d2000000-0000-0000-0000-000000000007', 'postpartum_months_1_3', 'CN', 'social_support',
 'Trustworthy postpartum community and information.',
 'Large platforms (Babytree, Meiyou).',
 'Content is commercial and largely anecdotal, not evidence-rated.',
 'medium', 'An evidence-rated companion for the Chinese postpartum audience.', 'Very large Chinese user base'),
('d2000000-0000-0000-0000-000000000008', 'postpartum_months_1_3', 'AU', 'emotional_mental',
 'Continuous perinatal mental-health support beyond the early weeks.',
 'COPE resources, GPs, some telehealth.',
 'Support is front-loaded; continuity through the first year is weak.',
 'high', 'A year-long perinatal mental-health companion with check-ins and escalation.', '>1 in 10 mothers'),
('d2000000-0000-0000-0000-000000000009', 'preconception', 'US', 'medical_clinical',
 'Trustworthy preconception planning (health, timing, supplements).',
 'Prenatal-vitamin brands (Ritual, Perelel, Needed), tracking apps, telehealth (Kin Fertility).',
 'Marketing outpaces evidence; guidance is fragmented across products and apps.',
 'medium', 'An evidence-rated preconception planner that unifies health, timing and nutrition.', 'Everyone planning a pregnancy'),
('d2000000-0000-0000-0000-00000000000a', 'preconception', 'CN', 'nutritional',
 'Awareness of and access to preconception folic acid.',
 'National supplementation program, pharmacies, community platforms (Babytree).',
 'Awareness and adherence vary; little trusted, engaging guidance.',
 'medium', 'Engaging, evidence-based preconception guidance for the Chinese market.', 'Everyone planning a pregnancy in China')
on conflict (id) do nothing;

-- Link needs to the competitors that (partly) address them. Needs with NO link
-- are the whitespace — nobody is addressing them well.
insert into need_solutions (need_id, competitor_id) values
('d2000000-0000-0000-0000-000000000001', 'e1000000-0000-0000-0000-00000000000d'),
('d2000000-0000-0000-0000-000000000001', 'e1000000-0000-0000-0000-00000000000c'),
('d2000000-0000-0000-0000-000000000002', 'e1000000-0000-0000-0000-000000000012'),
('d2000000-0000-0000-0000-000000000002', 'e1000000-0000-0000-0000-000000000011'),
('d2000000-0000-0000-0000-000000000003', 'e1000000-0000-0000-0000-00000000000d'),
('d2000000-0000-0000-0000-000000000003', 'e1000000-0000-0000-0000-00000000000e'),
('d2000000-0000-0000-0000-000000000004', 'e1000000-0000-0000-0000-00000000000e'),
('d2000000-0000-0000-0000-000000000005', 'e1000000-0000-0000-0000-000000000013'),
('d2000000-0000-0000-0000-000000000007', 'e1000000-0000-0000-0000-000000000011'),
('d2000000-0000-0000-0000-000000000007', 'e1000000-0000-0000-0000-000000000012'),
('d2000000-0000-0000-0000-000000000009', 'e1000000-0000-0000-0000-000000000013'),
('d2000000-0000-0000-0000-000000000009', 'e1000000-0000-0000-0000-000000000008'),
('d2000000-0000-0000-0000-000000000009', 'e1000000-0000-0000-0000-000000000009'),
('d2000000-0000-0000-0000-00000000000a', 'e1000000-0000-0000-0000-000000000011')
-- d2..06 (weaning) and d2..08 (AU perinatal MH) intentionally have no links = whitespace
on conflict do nothing;

commit;
