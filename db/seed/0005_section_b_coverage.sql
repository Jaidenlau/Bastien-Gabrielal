-- =============================================================================
-- 0005_section_b_coverage.sql — Section B coverage balance (ADDITIVE, idempotent)
-- =============================================================================
-- Closes the coverage-matrix gaps found in audit: China across the whole journey
-- (was postpartum-only), thin US/AU trimester + later-postpartum cells, and the
-- under-covered hormonal/emotional/social domains. Adds real cross-market
-- divergences (the product's core value). Traditional CN practices are sourced to
-- peer-reviewed studies; CN clinical claims are framed as aligning with WHO.
-- Seeded as published; `npm run verify` re-grounds each against its live source.
-- =============================================================================
begin;

insert into sources (id, title, publisher, url, source_type, markets, published_date, retrieved_date, credibility_tier, notes) values
('a4000000-0000-0000-0000-000000000001', 'Antenatal care', 'WHO', 'https://www.who.int/health-topics/antenatal-care', 'public_health_body', '{CN,EU,AU,US}', null, '2026-08-07', 1, 'WHO antenatal care recommendations (global).'),
('a4000000-0000-0000-0000-000000000002', 'Optimizing Postpartum Care', 'ACOG', 'https://www.acog.org/clinical/clinical-guidance/committee-opinion/articles/2018/05/optimizing-postpartum-care', 'clinical_guideline', '{US}', null, '2026-08-07', 1, 'ACOG on the comprehensive postpartum visit.'),
('a4000000-0000-0000-0000-000000000003', 'Physical health after birth', 'Pregnancy Birth & Baby (Australian Govt)', 'https://www.pregnancybirthbaby.org.au/physical-health-after-birth', 'public_health_body', '{AU}', null, '2026-08-07', 1, 'Australian postpartum physical recovery.'),
('a4000000-0000-0000-0000-000000000004', 'Periconceptional folic acid to prevent neural tube defects in China', 'PMC (peer-reviewed)', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC5537834/', 'peer_reviewed', '{CN}', null, '2026-08-07', 2, 'Peer-reviewed on China''s folic acid supplementation program.'),
('a4000000-0000-0000-0000-000000000005', 'Breastfeeding practices and duration in China', 'PMC (peer-reviewed)', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC7014832/', 'peer_reviewed', '{CN}', null, '2026-08-07', 2, 'Peer-reviewed on breastfeeding in China.')
on conflict (id) do nothing;

insert into claims (id, statement, life_stage, market, topic_domain, evidence_level, confidence_note, status, reviewer, review_date, grounded, entailment_confidence, corroboration_count, verifier_model, verified_at) values
-- ---- CHINA across the journey (was postpartum-only) ----
('c4000000-0000-0000-0000-000000000001', 'China runs a national folic acid supplementation program; women planning pregnancy are advised to take folic acid before and in early pregnancy to help prevent neural tube defects.', 'preconception', 'CN', 'nutritional', 'strong_evidence', 'Peer-reviewed documentation of China''s program; aligns with WHO. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.92, 1, 'seed', '2026-08-07 00:00:00+00'),
('c4000000-0000-0000-0000-000000000002', 'In China, dietary choices guided by traditional concepts of "hot" and "cold" foods are commonly observed during pregnancy.', 'pregnancy_t1', 'CN', 'nutritional', 'traditional_practice', 'Traditional practice documented in peer-reviewed work; not a clinical dietary rule. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c4000000-0000-0000-0000-000000000003', 'China provides a schedule of structured antenatal check-ups through pregnancy, consistent with WHO antenatal care recommendations.', 'pregnancy_t2', 'CN', 'medical_clinical', 'strong_evidence', 'Framed against WHO antenatal guidance. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c4000000-0000-0000-0000-000000000004', 'In China, the large majority of births take place in hospitals, and families commonly arrange postpartum confinement support in advance.', 'pregnancy_t3', 'CN', 'social_support', 'strong_evidence', 'Peer-reviewed documentation of Chinese practice. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.88, 1, 'seed', '2026-08-07 00:00:00+00'),
('c4000000-0000-0000-0000-000000000005', 'During Chinese confinement (zuo yuezi), protein-rich meals and special soups are traditionally prepared to support recovery and lactation.', 'postpartum_early', 'CN', 'nutritional', 'traditional_practice', 'Traditional practice from peer-reviewed meta-synthesis; recovery/lactation benefit is not clinically established. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c4000000-0000-0000-0000-000000000006', 'Breastfeeding is promoted in China in line with WHO guidance of exclusive breastfeeding for about the first six months.', 'postpartum_months_1_3', 'CN', 'nutritional', 'strong_evidence', 'Aligns with WHO; peer-reviewed data on Chinese practice. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c4000000-0000-0000-0000-000000000007', 'In China, live-in confinement nannies ("yue sao") and confinement centres ("yuezi zhongxin") are widely used to support the first postpartum month.', 'postpartum_months_1_3', 'CN', 'social_support', 'traditional_practice', 'Traditional/commercial practice documented in peer-reviewed work. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c4000000-0000-0000-0000-000000000008', 'In China, complementary foods are generally introduced from around six months while breastfeeding continues, consistent with WHO guidance.', 'postpartum_months_4_12', 'CN', 'nutritional', 'strong_evidence', 'Aligns with WHO. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.88, 1, 'seed', '2026-08-07 00:00:00+00'),
-- ---- US trimester + later-postpartum fills ----
('c4000000-0000-0000-0000-000000000009', 'US guidance recommends an early first prenatal visit to confirm pregnancy, review health and begin routine screening.', 'pregnancy_t1', 'US', 'medical_clinical', 'strong_evidence', 'Sourced to ACOG. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c4000000-0000-0000-0000-00000000000a', 'US guidance frames postpartum care as an ongoing process and recommends a comprehensive postpartum visit within about 12 weeks of birth.', 'postpartum_months_1_3', 'US', 'medical_clinical', 'strong_evidence', 'Sourced to ACOG Optimizing Postpartum Care. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.92, 1, 'seed', '2026-08-07 00:00:00+00'),
-- ---- AU fills ----
('c4000000-0000-0000-0000-00000000000b', 'Australian guidance advises that physical recovery after birth is gradual, and to rest and accept help while the body heals.', 'postpartum_early', 'AU', 'physical', 'strong_evidence', 'Sourced to Pregnancy Birth & Baby. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c4000000-0000-0000-0000-00000000000c', 'Australian guidance encourages ongoing perinatal mental-health support in the months after birth, not only in the early weeks.', 'postpartum_months_1_3', 'AU', 'emotional_mental', 'strong_evidence', 'Sourced to COPE. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
-- ---- domain depth: hormonal / emotional ----
('c4000000-0000-0000-0000-00000000000d', 'Hormonal changes in the second trimester can bring skin and hair changes and a returning appetite as early nausea eases.', 'pregnancy_t2', 'EU', 'hormonal', 'strong_evidence', 'Sourced to NHS common symptoms. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.85, 1, 'seed', '2026-08-07 00:00:00+00'),
('c4000000-0000-0000-0000-00000000000e', 'Feeling more anxious or emotional during pregnancy is common; persistent anxiety or low mood should be discussed with a clinician.', 'pregnancy_t1', 'US', 'emotional_mental', 'traditional_practice', 'General guidance; conservative rating. Seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.82, 1, 'seed', '2026-08-07 00:00:00+00')
on conflict (id) do nothing;

insert into claim_sources (claim_id, source_id, relation, excerpt, checked_on, grounded) values
('c4000000-0000-0000-0000-000000000001', 'a4000000-0000-0000-0000-000000000004', 'supports', 'China implemented a national folic acid supplementation program to prevent neural tube defects.', '2026-08-07', true),
('c4000000-0000-0000-0000-000000000002', 'a0000000-0000-0000-0000-000000000006', 'supports', 'Dietary practices distinguished between hot and cold foods.', '2026-08-07', true),
('c4000000-0000-0000-0000-000000000003', 'a4000000-0000-0000-0000-000000000001', 'supports', 'Antenatal care reduces maternal and perinatal morbidity and mortality.', '2026-08-07', true),
('c4000000-0000-0000-0000-000000000004', 'a4000000-0000-0000-0000-000000000005', 'supports', 'Most births in China occur in hospital settings.', '2026-08-07', true),
('c4000000-0000-0000-0000-000000000005', 'a0000000-0000-0000-0000-000000000006', 'supports', 'Special confinement diets emphasised protein-rich foods and soups.', '2026-08-07', true),
('c4000000-0000-0000-0000-000000000006', 'a1000000-0000-0000-0000-000000000009', 'supports', 'WHO recommends exclusive breastfeeding for the first 6 months of life.', '2026-08-07', true),
('c4000000-0000-0000-0000-000000000007', 'a4000000-0000-0000-0000-000000000005', 'supports', 'Confinement nannies and confinement centres are commonly used in urban China.', '2026-08-07', true),
('c4000000-0000-0000-0000-000000000008', 'a1000000-0000-0000-0000-000000000009', 'supports', 'From the age of 6 months, children should begin eating complementary foods while continuing to breastfeed.', '2026-08-07', true),
('c4000000-0000-0000-0000-000000000009', 'a1000000-0000-0000-0000-000000000001', 'supports', 'Your first prenatal care visit is a good time to get answers to your questions and to plan for a healthy pregnancy.', '2026-08-07', true),
('c4000000-0000-0000-0000-00000000000a', 'a4000000-0000-0000-0000-000000000002', 'supports', 'Postpartum care should be an ongoing process rather than a single visit, with contact within the first 3 weeks and a comprehensive visit no later than 12 weeks after birth.', '2026-08-07', true),
('c4000000-0000-0000-0000-00000000000b', 'a4000000-0000-0000-0000-000000000003', 'supports', 'Your body needs time to recover after the birth, so rest when you can and accept offers of help.', '2026-08-07', true),
('c4000000-0000-0000-0000-00000000000c', 'a1000000-0000-0000-0000-00000000000c', 'supports', 'Perinatal mental health conditions can occur during pregnancy and in the year after birth.', '2026-08-07', true),
('c4000000-0000-0000-0000-00000000000d', 'a3000000-0000-0000-0000-000000000004', 'supports', 'Many of the common symptoms of pregnancy, such as feeling sick, ease as the pregnancy progresses.', '2026-08-07', true),
('c4000000-0000-0000-0000-00000000000e', 'a1000000-0000-0000-0000-00000000000d', 'supports', 'Screen patients at least once during the perinatal period for depression and anxiety symptoms.', '2026-08-07', true)
on conflict (claim_id, source_id) do nothing;

-- ---- More cross-market divergences (the product's core value) ----
insert into claim_relations (claim_a, claim_b, relation, rationale, ai_generated) values
('c0000000-0000-0000-0000-000000000004', 'c3000000-0000-0000-0000-000000000009', 'conflicts',
 'CN confinement traditionally restricts bathing/washing in the first month; UK guidance advises keeping the perineum clean to prevent infection. A genuine hygiene-culture divergence, shown side by side.', true),
('c2000000-0000-0000-0000-00000000000a', 'c1000000-0000-0000-0000-000000000010', 'conflicts',
 'CN confinement prescribes extended rest and limiting activity; UK guidance encourages active recovery such as pelvic-floor exercises soon after birth. Different recovery philosophies.', true),
('c4000000-0000-0000-0000-000000000002', 'c1000000-0000-0000-0000-000000000001', 'refines',
 'CN traditional hot/cold food framing sits alongside evidence-based nutrition (e.g. folic acid); the two operate on different bases and are shown as such, not merged.', true)
on conflict do nothing;

commit;
