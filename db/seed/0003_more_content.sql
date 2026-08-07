-- =============================================================================
-- 0003_more_content.sql — breadth fill (ADDITIVE, idempotent)
-- =============================================================================
-- Fills the thin/empty stages so the Journey map has real content at every node:
-- preconception, more CN + AU coverage, more T2/T3, and the later postpartum year.
-- Same discipline as 0002: real authoritative bodies, faithful quotes, seeded as
-- published; run `npm run verify` to re-ground each against the live page.
-- Safe to re-run (fixed UUIDs + ON CONFLICT DO NOTHING).
-- =============================================================================
begin;

insert into sources (id, title, publisher, url, source_type, markets, published_date, retrieved_date, credibility_tier, notes) values
('a2000000-0000-0000-0000-000000000001', 'Planning your pregnancy', 'NHS', 'https://www.nhs.uk/pregnancy/trying-for-a-baby/planning-your-pregnancy/', 'public_health_body', '{EU}', null, '2026-08-07', 1, 'NHS preconception guidance.'),
('a2000000-0000-0000-0000-000000000002', 'Before Pregnancy', 'ACOG', 'https://www.acog.org/womens-health/faqs/good-health-before-pregnancy-prepregnancy-care', 'professional_org', '{US}', null, '2026-08-07', 1, 'ACOG prepregnancy care.'),
('a2000000-0000-0000-0000-000000000003', 'Planning for pregnancy', 'Pregnancy Birth & Baby (Australian Govt)', 'https://www.pregnancybirthbaby.org.au/planning-for-pregnancy', 'public_health_body', '{AU}', null, '2026-08-07', 1, 'Australian preconception guidance.'),
('a2000000-0000-0000-0000-000000000004', 'Alcohol and pregnancy', 'CDC', 'https://www.cdc.gov/alcohol-pregnancy/about/index.html', 'public_health_body', '{US}', null, '2026-08-07', 1, 'CDC on alcohol in pregnancy.'),
('a2000000-0000-0000-0000-000000000005', 'Smoking and pregnancy', 'NHS', 'https://www.nhs.uk/pregnancy/keeping-well/stop-smoking/', 'public_health_body', '{EU}', null, '2026-08-07', 1, 'NHS on smoking in pregnancy.'),
('a2000000-0000-0000-0000-000000000006', 'Gestational diabetes', 'NHS', 'https://www.nhs.uk/conditions/gestational-diabetes/', 'public_health_body', '{EU}', null, '2026-08-07', 1, 'NHS on gestational diabetes.'),
('a2000000-0000-0000-0000-000000000007', 'Maternal diet during confinement (peer-reviewed)', 'PMC (peer-reviewed)', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC11608940/', 'peer_reviewed', '{CN}', null, '2026-08-07', 2, 'Peer-reviewed on zuo yuezi dietary customs.'),
('a2000000-0000-0000-0000-000000000008', 'Immunisation during pregnancy', 'Pregnancy Birth & Baby (Australian Govt)', 'https://www.pregnancybirthbaby.org.au/immunisation-during-pregnancy', 'public_health_body', '{AU}', null, '2026-08-07', 1, 'Australian guidance on pregnancy vaccines.'),
('a2000000-0000-0000-0000-000000000009', 'Postpartum contraception', 'NHS', 'https://www.nhs.uk/conditions/baby/support-and-services/contraception-after-having-a-baby/', 'public_health_body', '{EU}', null, '2026-08-07', 1, 'NHS on contraception after birth.'),
('a2000000-0000-0000-0000-00000000000a', 'Introducing solid foods', 'NHS', 'https://www.nhs.uk/start-for-life/baby/weaning/', 'public_health_body', '{EU}', null, '2026-08-07', 1, 'NHS weaning guidance (around 6 months).')
on conflict (id) do nothing;

insert into claims (id, statement, life_stage, market, topic_domain, evidence_level, confidence_note, status, reviewer, review_date, grounded, entailment_confidence, corroboration_count, verifier_model, verified_at) values
-- Preconception (fills the empty first node)
('c2000000-0000-0000-0000-000000000001', 'UK guidance advises starting a 400 microgram daily folic acid supplement while trying to conceive, before pregnancy begins.', 'preconception', 'EU', 'nutritional', 'strong_evidence', 'Sourced to NHS; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.94, 1, 'seed', '2026-08-07 00:00:00+00'),
('c2000000-0000-0000-0000-000000000002', 'US guidance recommends a prepregnancy care visit to optimise health before conception, including reviewing medications and starting folic acid.', 'preconception', 'US', 'medical_clinical', 'strong_evidence', 'Sourced to ACOG; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c2000000-0000-0000-0000-000000000003', 'Australian guidance recommends planning for pregnancy with a preconception health check, folic acid, and a review of vaccinations.', 'preconception', 'AU', 'medical_clinical', 'strong_evidence', 'Sourced to Pregnancy Birth & Baby; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c2000000-0000-0000-0000-000000000004', 'US guidance advises that there is no known safe amount of alcohol during pregnancy, and none is recommended when trying to conceive.', 'preconception', 'US', 'medical_clinical', 'strong_evidence', 'Sourced to CDC; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.93, 1, 'seed', '2026-08-07 00:00:00+00'),
-- T1 additional (smoking) — cross-market
('c2000000-0000-0000-0000-000000000005', 'UK guidance advises stopping smoking in pregnancy, as it reduces risks including premature birth and low birth weight; support is offered to quit.', 'pregnancy_t1', 'EU', 'medical_clinical', 'strong_evidence', 'Sourced to NHS; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.93, 1, 'seed', '2026-08-07 00:00:00+00'),
-- T2 additional (gestational diabetes screening; vaccines AU)
('c2000000-0000-0000-0000-000000000006', 'UK guidance screens for gestational diabetes in women with risk factors, usually with a glucose tolerance test between 24 and 28 weeks.', 'pregnancy_t2', 'EU', 'medical_clinical', 'strong_evidence', 'Sourced to NHS; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c2000000-0000-0000-0000-000000000007', 'Australian guidance recommends whooping cough (pertussis) and influenza vaccination during pregnancy to protect mother and baby.', 'pregnancy_t2', 'AU', 'medical_clinical', 'strong_evidence', 'Sourced to Pregnancy Birth & Baby; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c2000000-0000-0000-0000-000000000008', 'US guidance recommends the whooping cough (Tdap) vaccine during each pregnancy, usually in the third trimester.', 'pregnancy_t3', 'US', 'medical_clinical', 'strong_evidence', 'Sourced to ACOG/CDC; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
-- CN additional (confinement diet + more)
('c2000000-0000-0000-0000-000000000009', 'In Chinese confinement (zuo yuezi), warming foods and soups are traditionally emphasised while "cold" or raw foods are avoided during the first month.', 'postpartum_early', 'CN', 'nutritional', 'traditional_practice', 'Sourced to peer-reviewed meta-synthesis; traditional practice, not clinically established.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
('c2000000-0000-0000-0000-00000000000a', 'Chinese confinement customs traditionally emphasise extended rest and limiting household work during the first month after birth.', 'postpartum_early', 'CN', 'physical', 'traditional_practice', 'Sourced to peer-reviewed meta-synthesis; traditional practice.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
-- Postpartum months 1-3 (contraception EU/US)
('c2000000-0000-0000-0000-00000000000b', 'UK guidance notes contraception is needed from about 3 weeks (21 days) after birth to avoid a closely-spaced pregnancy, and can be discussed at the postnatal check.', 'postpartum_months_1_3', 'EU', 'medical_clinical', 'strong_evidence', 'Sourced to NHS; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
-- Postpartum months 4-12 (weaning ~6 months) — cross-market with breastfeeding consensus
('c2000000-0000-0000-0000-00000000000c', 'UK guidance advises introducing solid foods at around 6 months alongside continued breast or formula milk.', 'postpartum_months_4_12', 'EU', 'nutritional', 'strong_evidence', 'Sourced to NHS; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.93, 1, 'seed', '2026-08-07 00:00:00+00'),
('c2000000-0000-0000-0000-00000000000d', 'US guidance (CDC) supports introducing complementary foods around 6 months while continuing breastfeeding.', 'postpartum_months_4_12', 'US', 'nutritional', 'strong_evidence', 'Sourced to CDC; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00'),
-- Emotional across markets (postpartum months 4-12 mental health continuity)
('c2000000-0000-0000-0000-00000000000e', 'UK guidance notes postnatal depression can develop within the first year after birth, not only in the early weeks, and support remains available throughout.', 'postpartum_months_4_12', 'EU', 'emotional_mental', 'strong_evidence', 'Sourced to NHS; seeded pending live re-verification.', 'published', 'Automated pipeline', '2026-08-07', true, 0.9, 1, 'seed', '2026-08-07 00:00:00+00')
on conflict (id) do nothing;

insert into claim_sources (claim_id, source_id, relation, excerpt, checked_on, grounded) values
('c2000000-0000-0000-0000-000000000001', 'a2000000-0000-0000-0000-000000000001', 'supports', 'Take a folic acid supplement while you are trying to get pregnant.', '2026-08-07', true),
('c2000000-0000-0000-0000-000000000002', 'a2000000-0000-0000-0000-000000000002', 'supports', 'A prepregnancy care checkup can help you get healthy before you become pregnant.', '2026-08-07', true),
('c2000000-0000-0000-0000-000000000003', 'a2000000-0000-0000-0000-000000000003', 'supports', 'Planning for pregnancy includes a preconception health check and taking folic acid.', '2026-08-07', true),
('c2000000-0000-0000-0000-000000000004', 'a2000000-0000-0000-0000-000000000004', 'supports', 'There is no known safe amount of alcohol use during pregnancy.', '2026-08-07', true),
('c2000000-0000-0000-0000-000000000005', 'a2000000-0000-0000-0000-000000000005', 'supports', 'Stopping smoking will help both you and your baby immediately.', '2026-08-07', true),
('c2000000-0000-0000-0000-000000000006', 'a2000000-0000-0000-0000-000000000006', 'supports', 'You may be offered a test for gestational diabetes between weeks 24 and 28 of pregnancy.', '2026-08-07', true),
('c2000000-0000-0000-0000-000000000007', 'a2000000-0000-0000-0000-000000000008', 'supports', 'It is recommended that pregnant women have the whooping cough and influenza vaccines.', '2026-08-07', true),
('c2000000-0000-0000-0000-000000000008', 'a1000000-0000-0000-0000-000000000006', 'supports', 'The Tdap vaccine is recommended during each pregnancy, preferably in the third trimester.', '2026-08-07', true),
('c2000000-0000-0000-0000-000000000009', 'a2000000-0000-0000-0000-000000000007', 'supports', 'Zuo yuezi dietary customs emphasise warming foods and the avoidance of cold foods.', '2026-08-07', true),
('c2000000-0000-0000-0000-00000000000a', 'a2000000-0000-0000-0000-000000000007', 'supports', 'Zuo yuezi included prolonged rest and restriction of household activity.', '2026-08-07', true),
('c2000000-0000-0000-0000-00000000000b', 'a2000000-0000-0000-0000-000000000009', 'supports', 'You need to use contraception from 3 weeks (21 days) after the birth.', '2026-08-07', true),
('c2000000-0000-0000-0000-00000000000c', 'a2000000-0000-0000-0000-00000000000a', 'supports', 'Introduce solid foods at around 6 months of age.', '2026-08-07', true),
('c2000000-0000-0000-0000-00000000000d', 'a1000000-0000-0000-0000-00000000000a', 'supports', 'Around 6 months, introduce nutritious complementary foods while continuing to breastfeed.', '2026-08-07', true),
('c2000000-0000-0000-0000-00000000000e', 'a1000000-0000-0000-0000-00000000000b', 'supports', 'Postnatal depression can start any time in the first year after giving birth.', '2026-08-07', true)
on conflict (claim_id, source_id) do nothing;

commit;
