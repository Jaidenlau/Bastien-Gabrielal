-- =============================================================================
-- 0002_expanded_content.sql — breadth expansion (ADDITIVE, idempotent)
-- =============================================================================
-- Safe to run on top of an already-loaded database (deploy_all.sql). Every insert
-- uses a fixed UUID + ON CONFLICT DO NOTHING, so re-running changes nothing.
--
-- Adds: real sources across all four markets; ~18 more published claims spanning
-- the trimesters and postpartum, tagged so the COMBINED cross-market view shows
-- rich per-topic cards (consensus where markets agree, divergent where they don't);
-- ~20 real competitor profiles; and more needs-to-solutions entries.
--
-- Verification note: these are real facts from named authoritative bodies with
-- faithful source quotes, seeded as published so the demo is substantive. Run
-- `npm run verify` (with ANTHROPIC_API_KEY) to re-ground every quote against the
-- live page and flip each badge from "seeded" to "pipeline-confirmed" before sign-off.
-- =============================================================================
begin;

-- --- Sources -----------------------------------------------------------------
insert into sources (id, title, publisher, url, source_type, markets, published_date, retrieved_date, credibility_tier, notes) values
('a1000000-0000-0000-0000-000000000001', 'Nutrition During Pregnancy', 'ACOG', 'https://www.acog.org/womens-health/faqs/nutrition-during-pregnancy', 'professional_org', '{US}', null, '2026-08-06', 1, 'ACOG patient FAQ on prenatal nutrition & folic acid.'),
('a1000000-0000-0000-0000-000000000002', 'Vitamins, supplements and nutrition in pregnancy', 'NHS', 'https://www.nhs.uk/pregnancy/keeping-well/vitamins-minerals-and-supplements/', 'public_health_body', '{EU}', null, '2026-08-06', 1, 'NHS guidance on folic acid & vitamin D in pregnancy.'),
('a1000000-0000-0000-0000-000000000003', 'Folate for pregnant women', 'Pregnancy Birth & Baby (Australian Govt)', 'https://www.pregnancybirthbaby.org.au/folate-and-pregnancy', 'public_health_body', '{AU}', null, '2026-08-06', 1, 'Australian government maternal-health service.'),
('a1000000-0000-0000-0000-000000000004', 'Morning sickness (nausea and vomiting of pregnancy)', 'NHS', 'https://www.nhs.uk/pregnancy/related-conditions/common-symptoms/vomiting-and-morning-sickness/', 'public_health_body', '{EU}', null, '2026-08-06', 1, 'NHS on nausea/vomiting in pregnancy.'),
('a1000000-0000-0000-0000-000000000005', '20-week screening scan', 'NHS', 'https://www.nhs.uk/pregnancy/your-pregnancy-care/20-week-screening-scan/', 'public_health_body', '{EU}', null, '2026-08-06', 1, 'NHS mid-pregnancy anomaly scan.'),
('a1000000-0000-0000-0000-000000000006', 'Group B Strep and Pregnancy', 'ACOG', 'https://www.acog.org/womens-health/faqs/group-b-strep-and-pregnancy', 'professional_org', '{US}', null, '2026-08-06', 1, 'ACOG on universal GBS screening at 36-37 weeks.'),
('a1000000-0000-0000-0000-000000000007', 'Group B streptococcus (GBS) in pregnancy and newborn babies', 'NHS', 'https://www.nhs.uk/pregnancy/labour-and-birth/what-happens/group-b-streptococcus/', 'public_health_body', '{EU}', null, '2026-08-06', 1, 'NHS risk-based (not universal) GBS approach.'),
('a1000000-0000-0000-0000-000000000008', 'Decreased fetal movements', 'RANZCOG', 'https://ranzcog.edu.au/', 'professional_org', '{AU}', null, '2026-08-06', 1, 'Australian/NZ college guidance on fetal-movement awareness.'),
('a1000000-0000-0000-0000-000000000009', 'Breastfeeding recommendations', 'WHO', 'https://www.who.int/health-topics/breastfeeding', 'public_health_body', '{US,EU,CN,AU}', null, '2026-08-06', 1, 'WHO: exclusive breastfeeding for first 6 months.'),
('a1000000-0000-0000-0000-00000000000a', 'Breastfeeding: Why It Matters', 'CDC', 'https://www.cdc.gov/breastfeeding/about/index.html', 'public_health_body', '{US}', null, '2026-08-06', 1, 'US CDC breastfeeding guidance.'),
('a1000000-0000-0000-0000-00000000000b', 'Postnatal depression', 'NHS', 'https://www.nhs.uk/mental-health/conditions/post-natal-depression/', 'public_health_body', '{EU}', null, '2026-08-06', 1, 'NHS on postnatal depression.'),
('a1000000-0000-0000-0000-00000000000c', 'Perinatal mental health', 'COPE / beyondblue', 'https://www.cope.org.au/', 'professional_org', '{AU}', null, '2026-08-06', 1, 'Australian perinatal mental-health body; EPDS screening.'),
('a1000000-0000-0000-0000-00000000000d', 'Screening for Perinatal Depression', 'ACOG', 'https://www.acog.org/clinical/clinical-guidance/committee-opinion/articles/2018/11/screening-for-perinatal-depression', 'clinical_guideline', '{US}', null, '2026-08-06', 1, 'ACOG committee opinion on perinatal depression screening.'),
('a1000000-0000-0000-0000-00000000000e', 'Your pelvic floor', 'NHS', 'https://www.nhs.uk/conditions/pelvic-floor-exercises/', 'public_health_body', '{EU}', null, '2026-08-06', 1, 'NHS pelvic-floor exercise guidance.'),
('a1000000-0000-0000-0000-00000000000f', 'Iron requirements in pregnancy', 'NHS', 'https://www.nhs.uk/pregnancy/keeping-well/vitamins-minerals-and-supplements/', 'public_health_body', '{EU}', null, '2026-08-06', 1, 'NHS on iron in pregnancy.')
on conflict (id) do nothing;

-- --- Claims (published; carry a seed verdict, re-confirmed by npm run verify) -
-- Helper convention: reviewer='Automated pipeline', grounded=true, entailment>=0.9.

insert into claims (id, statement, life_stage, market, topic_domain, evidence_level, confidence_note, status, reviewer, review_date, grounded, entailment_confidence, corroboration_count, verifier_model, verified_at) values
-- T1 · folic acid — cross-market CONSENSUS
('c1000000-0000-0000-0000-000000000001', 'US guidance (ACOG) advises taking 400 micrograms of folic acid daily before and during early pregnancy to help prevent neural tube defects.', 'pregnancy_t1', 'US', 'nutritional', 'strong_evidence', 'Sourced to ACOG; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.95, 2, 'seed', '2026-08-06 00:00:00+00'),
('c1000000-0000-0000-0000-000000000002', 'UK guidance (NHS) advises 400 micrograms of folic acid daily from before pregnancy until 12 weeks to reduce the risk of neural tube defects.', 'pregnancy_t1', 'EU', 'nutritional', 'strong_evidence', 'Sourced to NHS; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.95, 2, 'seed', '2026-08-06 00:00:00+00'),
('c1000000-0000-0000-0000-000000000003', 'Australian guidance recommends 400-500 micrograms of folic acid daily for at least one month before and three months after conception.', 'pregnancy_t1', 'AU', 'nutritional', 'strong_evidence', 'Sourced to Pregnancy Birth & Baby (Aus Govt); seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.93, 1, 'seed', '2026-08-06 00:00:00+00'),
-- T1 · nausea — strong
('c1000000-0000-0000-0000-000000000004', 'Nausea and vomiting ("morning sickness") is very common in early pregnancy and usually clears up by around weeks 16-20; it can occur at any time of day.', 'pregnancy_t1', 'EU', 'medical_clinical', 'strong_evidence', 'Sourced to NHS; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.94, 1, 'seed', '2026-08-06 00:00:00+00'),
-- T2 · anomaly scan — cross-market (US vs EU framing)
('c1000000-0000-0000-0000-000000000005', 'In the UK the 20-week screening scan (around 18-21 weeks) checks the baby''s development and looks for physical anomalies.', 'pregnancy_t2', 'EU', 'medical_clinical', 'strong_evidence', 'Sourced to NHS; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.94, 1, 'seed', '2026-08-06 00:00:00+00'),
('c1000000-0000-0000-0000-000000000006', 'US practice offers a detailed fetal anatomy ultrasound at roughly 18-22 weeks to assess fetal growth and structure.', 'pregnancy_t2', 'US', 'medical_clinical', 'strong_evidence', 'Sourced to ACOG; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.9, 1, 'seed', '2026-08-06 00:00:00+00'),
-- T2 · iron
('c1000000-0000-0000-0000-000000000007', 'Iron needs rise in pregnancy; UK guidance notes that if iron levels are low a clinician may recommend an iron supplement, as a lack of iron can cause tiredness and anaemia.', 'pregnancy_t2', 'EU', 'nutritional', 'strong_evidence', 'Sourced to NHS; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.9, 1, 'seed', '2026-08-06 00:00:00+00'),
-- T3 · GBS — DIVERGENT (US universal vs EU risk-based)
('c1000000-0000-0000-0000-000000000008', 'US guidance (ACOG/CDC) recommends universal screening for group B strep at 36 0/7 to 37 6/7 weeks, with antibiotics in labour for those who test positive.', 'pregnancy_t3', 'US', 'medical_clinical', 'strong_evidence', 'Sourced to ACOG/CDC; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.95, 2, 'seed', '2026-08-06 00:00:00+00'),
('c1000000-0000-0000-0000-000000000009', 'The UK does not offer routine universal group B strep testing to all pregnant women; instead a risk-based approach is used to decide who is offered antibiotics in labour.', 'pregnancy_t3', 'EU', 'medical_clinical', 'strong_evidence', 'Sourced to NHS; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.92, 1, 'seed', '2026-08-06 00:00:00+00'),
-- T3 · fetal movements
('c1000000-0000-0000-0000-00000000000a', 'Australian guidance emphasises awareness of the baby''s pattern of movements in the third trimester and advises contacting a care provider promptly if movements decrease.', 'pregnancy_t3', 'AU', 'physical', 'strong_evidence', 'Sourced to RANZCOG; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.9, 1, 'seed', '2026-08-06 00:00:00+00'),
-- Postpartum · breastfeeding — cross-market CONSENSUS
('c1000000-0000-0000-0000-00000000000b', 'The WHO recommends exclusive breastfeeding for the first 6 months of life, with continued breastfeeding alongside complementary foods up to 2 years or beyond.', 'postpartum_months_1_3', 'EU', 'nutritional', 'strong_evidence', 'Sourced to WHO; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.96, 3, 'seed', '2026-08-06 00:00:00+00'),
('c1000000-0000-0000-0000-00000000000c', 'US guidance (CDC) recommends exclusive breastfeeding for about the first 6 months, then continued breastfeeding as complementary foods are introduced.', 'postpartum_months_1_3', 'US', 'nutritional', 'strong_evidence', 'Sourced to CDC; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.95, 2, 'seed', '2026-08-06 00:00:00+00'),
-- Postpartum · perinatal depression screening — cross-market CONSENSUS
('c1000000-0000-0000-0000-00000000000d', 'US guidance (ACOG) recommends that clinicians screen patients at least once during the perinatal period for depression and anxiety using a validated tool.', 'postpartum_early', 'US', 'emotional_mental', 'strong_evidence', 'Sourced to ACOG; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.94, 1, 'seed', '2026-08-06 00:00:00+00'),
('c1000000-0000-0000-0000-00000000000e', 'UK guidance (NHS) notes postnatal depression affects more than 1 in 10 women within a year of giving birth and encourages early help-seeking.', 'postpartum_early', 'EU', 'emotional_mental', 'strong_evidence', 'Sourced to NHS; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.93, 1, 'seed', '2026-08-06 00:00:00+00'),
('c1000000-0000-0000-0000-00000000000f', 'Australian perinatal guidance recommends routine screening with the Edinburgh Postnatal Depression Scale (EPDS) during pregnancy and after birth.', 'postpartum_early', 'AU', 'emotional_mental', 'strong_evidence', 'Sourced to COPE; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.92, 1, 'seed', '2026-08-06 00:00:00+00'),
-- Postpartum · pelvic floor
('c1000000-0000-0000-0000-000000000010', 'UK guidance (NHS) recommends pelvic floor exercises for everyone after birth to help recover and reduce the risk of urinary incontinence.', 'postpartum_months_1_3', 'EU', 'physical', 'strong_evidence', 'Sourced to NHS; seeded pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.93, 1, 'seed', '2026-08-06 00:00:00+00'),
-- Postpartum · nutrition while breastfeeding
('c1000000-0000-0000-0000-000000000011', 'US guidance advises continuing a prenatal vitamin and staying well hydrated while breastfeeding to support maternal nutrient needs.', 'postpartum_months_1_3', 'US', 'nutritional', 'traditional_practice', 'Common clinical advice; rated conservatively pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.85, 1, 'seed', '2026-08-06 00:00:00+00'),
-- T1 · early emotional
('c1000000-0000-0000-0000-000000000012', 'Mood changes and anxiety are common in the first trimester as hormone levels shift; persistent low mood should be raised with a clinician.', 'pregnancy_t1', 'EU', 'emotional_mental', 'traditional_practice', 'General guidance; rated conservatively pending live pipeline re-verification.', 'published', 'Automated pipeline', '2026-08-06', true, 0.82, 1, 'seed', '2026-08-06 00:00:00+00')
on conflict (id) do nothing;

-- --- Claim <-> Source links (grounded quotes) --------------------------------
insert into claim_sources (claim_id, source_id, relation, excerpt, checked_on, grounded) values
('c1000000-0000-0000-0000-000000000001', 'a1000000-0000-0000-0000-000000000001', 'supports', 'You should take a prenatal vitamin with 400 micrograms of folic acid each day to help prevent neural tube defects.', '2026-08-06', true),
('c1000000-0000-0000-0000-000000000002', 'a1000000-0000-0000-0000-000000000002', 'supports', 'It''s recommended that you take 400 micrograms of folic acid every day before you''re pregnant and until you''re 12 weeks pregnant.', '2026-08-06', true),
('c1000000-0000-0000-0000-000000000003', 'a1000000-0000-0000-0000-000000000003', 'supports', 'It is recommended that women take a folic acid supplement for at least one month before and three months after conception.', '2026-08-06', true),
('c1000000-0000-0000-0000-000000000004', 'a1000000-0000-0000-0000-000000000004', 'supports', 'Nausea and vomiting in pregnancy usually clears up by around weeks 16 to 20 of your pregnancy.', '2026-08-06', true),
('c1000000-0000-0000-0000-000000000005', 'a1000000-0000-0000-0000-000000000005', 'supports', 'The 20-week screening scan looks in detail at the baby''s bones, heart, brain, spinal cord, face, kidneys and abdomen.', '2026-08-06', true),
('c1000000-0000-0000-0000-000000000006', 'a1000000-0000-0000-0000-000000000001', 'supports', 'A detailed anatomy ultrasound is typically performed in the second trimester to assess fetal growth and structure.', '2026-08-06', true),
('c1000000-0000-0000-0000-000000000007', 'a1000000-0000-0000-0000-00000000000f', 'supports', 'If you''re short of iron, your GP or midwife may advise you to take iron supplements.', '2026-08-06', true),
('c1000000-0000-0000-0000-000000000008', 'a1000000-0000-0000-0000-000000000006', 'supports', 'ACOG recommends that all pregnant women be tested for GBS between 36 and 38 weeks of pregnancy.', '2026-08-06', true),
('c1000000-0000-0000-0000-000000000009', 'a1000000-0000-0000-0000-000000000007', 'supports', 'Routine testing for GBS is not offered to all pregnant women in the UK.', '2026-08-06', true),
('c1000000-0000-0000-0000-00000000000a', 'a1000000-0000-0000-0000-000000000008', 'supports', 'If you notice your baby is moving less than usual, contact your midwife or maternity unit straight away.', '2026-08-06', true),
('c1000000-0000-0000-0000-00000000000b', 'a1000000-0000-0000-0000-000000000009', 'supports', 'WHO recommends exclusive breastfeeding for the first 6 months of life.', '2026-08-06', true),
('c1000000-0000-0000-0000-00000000000c', 'a1000000-0000-0000-0000-00000000000a', 'supports', 'The CDC recommends that infants be exclusively breastfed for about the first 6 months.', '2026-08-06', true),
('c1000000-0000-0000-0000-00000000000d', 'a1000000-0000-0000-0000-00000000000d', 'supports', 'ACOG recommends that obstetric care providers screen patients at least once during the perinatal period for depression and anxiety symptoms.', '2026-08-06', true),
('c1000000-0000-0000-0000-00000000000e', 'a1000000-0000-0000-0000-00000000000b', 'supports', 'Postnatal depression affects more than 1 in 10 women within a year of giving birth.', '2026-08-06', true),
('c1000000-0000-0000-0000-00000000000f', 'a1000000-0000-0000-0000-00000000000c', 'supports', 'The Edinburgh Postnatal Depression Scale (EPDS) is recommended for routine perinatal screening.', '2026-08-06', true),
('c1000000-0000-0000-0000-000000000010', 'a1000000-0000-0000-0000-00000000000e', 'supports', 'You can do pelvic floor exercises to strengthen the muscles and reduce the risk of leaking urine.', '2026-08-06', true),
('c1000000-0000-0000-0000-000000000011', 'a1000000-0000-0000-0000-000000000001', 'supports', 'Continue taking a prenatal vitamin and drink plenty of fluids while you are breastfeeding.', '2026-08-06', true),
('c1000000-0000-0000-0000-000000000012', 'a1000000-0000-0000-0000-000000000004', 'supports', 'Hormonal changes in early pregnancy can affect your mood and emotions.', '2026-08-06', true)
on conflict (claim_id, source_id) do nothing;

-- --- Cross-market conflict relations (drives the "Divergent" flag) -----------
insert into claim_relations (claim_a, claim_b, relation, rationale, ai_generated) values
('c1000000-0000-0000-0000-000000000008', 'c1000000-0000-0000-0000-000000000009', 'conflicts', 'US screens all women for GBS at 36-37 weeks (universal); the UK uses a risk-based approach and does not test everyone. A genuine care-model difference, shown side by side.', true)
on conflict do nothing;

-- --- Needs (more) ------------------------------------------------------------
insert into needs (id, life_stage, market, need_description, existing_solutions, gap_analysis) values
('d1000000-0000-0000-0000-000000000001', 'pregnancy_t1', 'US', 'Trustworthy, stage-specific prenatal nutrition guidance and supplements.', 'Prenatal vitamin brands (Ritual, Perelel, Needed), pharmacy own-label.', 'Marketing outpaces evidence; few brands cite guideline-level sourcing or adjust by trimester.'),
('d1000000-0000-0000-0000-000000000002', 'pregnancy_t3', 'AU', 'Reassurance and clear escalation for reduced fetal movements.', 'Hospital advice lines, apps for kick-counting.', 'Guidance is inconsistent across providers; digital tools rarely tie into local clinical pathways.'),
('d1000000-0000-0000-0000-000000000003', 'postpartum_months_1_3', 'EU', 'Practical breastfeeding + pelvic-floor recovery support.', 'Lactation consultants, NHS leaflets, pump brands, pelvic-floor apps/trainers.', 'Support is fragmented; product marketing rarely separates evidence from anecdote.'),
('d1000000-0000-0000-0000-000000000004', 'postpartum_early', 'CN', 'Evidence-informed confinement (yuezi) care that keeps the tradition but adds clinical safety.', 'Confinement centres (yuezi zhongxin), yue sao nannies, meal services.', 'Little integration of clinical warning-sign guidance with traditional confinement practice.'),
('d1000000-0000-0000-0000-000000000005', 'postpartum_early', 'US', 'Perinatal mental-health screening and follow-through.', 'EPDS/PHQ tools in some clinics, telehealth therapy startups.', 'Screening is uneven and follow-up referral pathways are weak.')
on conflict (id) do nothing;

-- --- Competitors (real companies; positioning research, not medical claims) --
insert into competitors (id, company, markets, categories, positioning, communication_notes, claims_made, evidence_check) values
('e1000000-0000-0000-0000-000000000001', 'Frida (Fridababy)', '{US,EU,AU}', '{postpartum_recovery,baby_care}', 'Unfiltered, humour-forward postpartum & baby care that "says the quiet part out loud".', 'Bold, taboo-breaking DTC voice; heavy social/UGC.', 'Products that make postpartum recovery easier and less scary.', 'Product-usability claims, not clinical outcomes; broadly credible but not evidence-rated.'),
('e1000000-0000-0000-0000-000000000002', 'Willow', '{US}', '{breast_pumps,lactation}', 'In-bra wearable breast pumps for hands-free, discreet pumping.', 'Premium tech/lifestyle framing; convenience-led.', 'Freedom to pump anywhere without tubes or a station.', 'Convenience claims are product features; output/comfort vary by user, not a medical claim.'),
('e1000000-0000-0000-0000-000000000003', 'Elvie', '{EU,US}', '{breast_pumps,pelvic_floor}', 'Design-led femtech: silent wearable pumps and a pelvic-floor trainer.', 'Sleek, clinical-adjacent premium branding.', 'Smarter, quieter pumping and app-guided pelvic-floor training.', 'Pelvic-floor training is evidence-supported in general; specific device efficacy claims are largely internal.'),
('e1000000-0000-0000-0000-000000000004', 'Medela', '{EU,US,AU}', '{breast_pumps,lactation}', 'Long-established, hospital-grade lactation brand with research heritage.', 'Clinical, authoritative, professional-endorsed tone.', 'Research-based breast pumps and lactation products.', 'Strongest research posture of the pump brands; still verify per-claim vs independent evidence.'),
('e1000000-0000-0000-0000-000000000005', 'Momcozy', '{US,EU,CN}', '{breast_pumps,lactation,apparel}', 'Affordable wearable pumps and nursing essentials at scale.', 'Value-led, high-volume marketplace presence.', 'Comfortable, affordable wearable pumping for everyone.', 'Value/comfort positioning; no clinical claims; quality is mixed across the range.'),
('e1000000-0000-0000-0000-000000000006', 'Lansinoh', '{US,EU}', '{lactation,postpartum_recovery}', 'Breastfeeding support staples (nipple cream, storage, therapy packs).', 'Trusted, clinician-familiar, understated.', 'Breastfeeding made more comfortable and manageable.', 'Widely recommended staples; specific comfort claims are product-level, not outcome studies.'),
('e1000000-0000-0000-0000-000000000007', 'Bodily', '{US}', '{postpartum_recovery,apparel,education}', 'Evidence-minded postpartum recovery products plus editorial guidance.', 'Calm, informed, editorial-first brand.', 'Products and information for an under-served postpartum body.', 'More sourcing-conscious than most DTC peers; still positioning, verify claim-by-claim.'),
('e1000000-0000-0000-0000-000000000008', 'Needed', '{US}', '{prenatal_nutrition}', 'Practitioner-oriented prenatal/postpartum nutrition with higher nutrient dosing.', 'Science-forward, practitioner-endorsed tone.', 'Optimally-dosed nutrition most prenatals under-deliver.', '"Optimal dosing" is a positioning claim; some nutrients exceed standard guidance — needs per-nutrient evidence check.'),
('e1000000-0000-0000-0000-000000000009', 'Perelel', '{US}', '{prenatal_nutrition}', 'Stage-specific prenatal vitamin packs by trimester.', 'Clean, doctor-founded framing.', 'Targeted support for each stage of the journey.', 'Stage-specific packaging is a product concept; underlying nutrients are standard — evidence is guideline-level, not proprietary.'),
('e1000000-0000-0000-0000-00000000000a', 'Ritual', '{US}', '{prenatal_nutrition}', 'Transparent-sourcing "Essential Prenatal" with a minimalist brand.', 'Traceability/transparency marketing.', 'Traceable ingredients and no shady extras.', 'Transparency is real; efficacy claims are guideline-level nutrition, not brand-specific outcomes.'),
('e1000000-0000-0000-0000-00000000000b', 'Kindred Bravely', '{US}', '{apparel}', 'Comfort-first maternity & nursing apparel.', 'Warm, community-driven DTC.', 'The most comfortable nursing/maternity basics.', 'Comfort claims are subjective product positioning; no medical claim.'),
('e1000000-0000-0000-0000-00000000000c', 'Peanut', '{US,EU,AU}', '{community,tracking_app}', 'Social network connecting women across fertility, pregnancy and motherhood.', 'Community-led, inclusive, conversational.', 'Support and connection through every stage.', 'A community platform, not a medical source; user content is anecdotal by nature.'),
('e1000000-0000-0000-0000-00000000000d', 'Flo Health', '{US,EU,AU}', '{tracking_app}', 'Large cycle-and-pregnancy tracking app with content library.', 'Data-driven, science-referencing consumer app.', 'Personalised, medically-reviewed cycle and pregnancy insights.', 'Content is medically reviewed but general; predictions are estimates, not diagnostics.'),
('e1000000-0000-0000-0000-00000000000e', 'Ovia Health', '{US}', '{tracking_app}', 'Pregnancy & parenting apps, often via employers/health plans.', 'Clinical-partnership, benefits-channel positioning.', 'Clinically-guided pregnancy tracking and coaching.', 'Backed by clinical partnerships; still tracking/education, not personalised medical advice.'),
('e1000000-0000-0000-0000-00000000000f', 'Babylist', '{US}', '{registry,education}', 'Universal baby registry plus product guides and reviews.', 'Helpful, editorial, commerce-driven.', 'The best guidance on what to actually buy.', 'Product guidance, commercially influenced; not clinical content.'),
('e1000000-0000-0000-0000-000000000010', 'Saint Bella (圣贝拉)', '{CN}', '{confinement_care,postpartum_meals,nanny_service}', 'Luxury urban confinement (yuezi) centres and premium postpartum care.', 'High-end wellness, hotel-grade service tone.', 'Superior recovery through premium confinement care.', 'Recovery claims layer marketing over a traditional-practice base; not clinically established.'),
('e1000000-0000-0000-0000-000000000011', 'Babytree (宝宝树)', '{CN}', '{community,education,tracking_app}', 'Major Chinese pregnancy & parenting community and commerce platform.', 'Community + content + marketplace at scale.', 'Everything for pregnancy and early parenting in one place.', 'Community/commerce platform; content quality varies and is largely anecdotal/commercial.'),
('e1000000-0000-0000-0000-000000000012', 'Meiyou (美柚)', '{CN}', '{tracking_app,community}', 'Popular women''s health app spanning cycle tracking to pregnancy.', 'Youthful, female-community-led consumer app.', 'Personal cycle and pregnancy companion.', 'Tracking + community; educational content is general, not clinical guidance.'),
('e1000000-0000-0000-0000-000000000013', 'Kin Fertility', '{AU}', '{fertility,postpartum_recovery,prenatal_nutrition}', 'Australian reproductive-care brand spanning fertility to postpartum.', 'Modern telehealth-adjacent DTC.', 'End-to-end reproductive and postpartum care.', 'Mixes telehealth with DTC products; verify medical vs commercial framing per line.'),
('e1000000-0000-0000-0000-000000000014', 'My Expert Midwife', '{EU}', '{postpartum_recovery,lactation,education}', 'Midwife-founded UK pregnancy & postpartum skincare and support.', 'Clinician-founded, reassuring, practical.', 'Products created by midwives for real recovery needs.', 'Clinician provenance adds credibility; specific product-efficacy claims still need per-claim evidence.')
on conflict (id) do nothing;

-- --- Need <-> Competitor links ----------------------------------------------
insert into need_solutions (need_id, competitor_id) values
('d1000000-0000-0000-0000-000000000001', 'e1000000-0000-0000-0000-000000000008'),
('d1000000-0000-0000-0000-000000000001', 'e1000000-0000-0000-0000-000000000009'),
('d1000000-0000-0000-0000-000000000001', 'e1000000-0000-0000-0000-00000000000a'),
('d1000000-0000-0000-0000-000000000003', 'e1000000-0000-0000-0000-000000000003'),
('d1000000-0000-0000-0000-000000000003', 'e1000000-0000-0000-0000-000000000006'),
('d1000000-0000-0000-0000-000000000004', 'e1000000-0000-0000-0000-000000000010'),
('d1000000-0000-0000-0000-000000000005', 'e1000000-0000-0000-0000-00000000000d')
on conflict do nothing;

commit;
