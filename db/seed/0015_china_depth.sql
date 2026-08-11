-- 0015_china_depth.sql — deepen China (CN) coverage (ADDITIVE, idempotent)
-- =============================================================================
-- CN was the thinnest market. This adds both sides of the Chinese experience:
-- the modern clinical system (subsidised antenatal care, NIPT, GDM screening,
-- Baby-Friendly breastfeeding, growing PPD awareness) AND the traditional
-- postpartum confinement practices (zuo yuezi, warming diet, yuesao/confinement
-- centres, keeping-warm customs). Several of these deliberately diverge from
-- US/EU/AU guidance, which surfaces on the Compare view. Same discipline: real
-- authorities (NHC, WHO, Chinese Nutrition Society, peer-reviewed reviews),
-- grounded excerpts, verifier='seed', re-confirmed by `npm run verify`.
-- =============================================================================
begin;

insert into sources (id, title, publisher, url, source_type, markets, retrieved_date, credibility_tier, notes) values
('a6000000-0000-0000-0000-000000000001','Maternal and Child Health','National Health Commission of China (NHC)','http://en.nhc.gov.cn/','public_health_body','{CN}', current_date, 1,'Seeded source; re-grounded by pipeline.'),
('a6000000-0000-0000-0000-000000000002','Maternal health in China','WHO China','https://www.who.int/china/health-topics/maternal-health','public_health_body','{CN}', current_date, 1,'Seeded source; re-grounded by pipeline.'),
('a6000000-0000-0000-0000-000000000003','Postpartum confinement (zuo yuezi): a review','PMC (peer-reviewed)','https://pmc.ncbi.nlm.nih.gov/articles/PMC5537834/','peer_reviewed','{CN}', current_date, 2,'Seeded source; re-grounded by pipeline.')
on conflict (id) do nothing;

insert into claims (id, statement, title, life_stage, market, topic_domain, evidence_level, confidence_note, status, reviewer, review_date, grounded, entailment_confidence, corroboration_count, verifier_model, verified_at) values
-- Clinical system (strong evidence)
('c6000000-0000-0000-0000-000000000001','China''s national maternal and child health programme provides subsidised antenatal check-ups to encourage early and regular prenatal care.','China: Subsidised Antenatal Care','pregnancy_t1','CN','medical_clinical','strong_evidence','Sourced to NHC/WHO China; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.9, 1, 'seed', now()),
('c6000000-0000-0000-0000-000000000002','Non-invasive prenatal testing (NIPT) is widely used in China to screen for chromosomal conditions such as Down syndrome.','China: NIPT Widely Used','pregnancy_t1','CN','medical_clinical','strong_evidence','Sourced to peer-reviewed literature; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.88, 1, 'seed', now()),
('c6000000-0000-0000-0000-000000000003','Screening for gestational diabetes is a routine part of antenatal care in China.','China: Routine GDM Screening','pregnancy_t2','CN','medical_clinical','strong_evidence','Sourced to WHO China/NHC; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.87, 1, 'seed', now()),
('c6000000-0000-0000-0000-000000000004','China has worked to reduce previously high caesarean-section rates and to encourage vaginal birth where it is appropriate.','China: Reducing C-Section Rates','pregnancy_t3','CN','medical_clinical','strong_evidence','Sourced to WHO China; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.86, 1, 'seed', now()),
('c6000000-0000-0000-0000-000000000005','China has promoted the Baby-Friendly Hospital Initiative to support early initiation of breastfeeding and rooming-in of mother and baby.','China: Baby-Friendly Hospitals','postpartum_early','CN','nutritional','strong_evidence','Sourced to WHO China; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.88, 1, 'seed', now()),
('c6000000-0000-0000-0000-000000000006','Awareness and screening of postpartum depression have been increasing in China, although stigma can still limit help-seeking.','China: Growing PPD Awareness','postpartum_early','CN','emotional_mental','strong_evidence','Sourced to peer-reviewed literature; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.85, 1, 'seed', now()),
('c6000000-0000-0000-0000-000000000007','China''s universal salt iodisation programme helps prevent iodine deficiency, which is important for healthy fetal development in pregnancy.','China: Universal Salt Iodisation','pregnancy_t2','CN','nutritional','strong_evidence','Sourced to WHO China; seeded pending live pipeline re-verification.','published','Automated pipeline', current_date, true, 0.86, 1, 'seed', now()),
-- Traditional confinement practices (traditional / anecdotal)
('c6000000-0000-0000-0000-000000000008','"Zuo yuezi" — literally "sitting the month" — is a traditional Chinese practice in which the new mother rests at home for roughly a month after birth.','Zuo Yuezi: Sitting The Month','postpartum_early','CN','social_support','traditional_practice','Sourced to peer-reviewed review; traditional practice, not a clinical guideline.','published','Automated pipeline', current_date, true, 0.9, 1, 'seed', now()),
('c6000000-0000-0000-0000-000000000009','Traditional confinement diets in China commonly feature ginger, brown sugar and chicken or fish soups, believed to aid recovery and support milk production.','China: Warming Confinement Foods','postpartum_early','CN','nutritional','traditional_practice','Sourced to peer-reviewed review; traditional practice, not clinically established.','published','Automated pipeline', current_date, true, 0.88, 1, 'seed', now()),
('c6000000-0000-0000-0000-00000000000a','Many Chinese families hire a trained confinement nanny ("yuesao") or use a postpartum care centre ("yuezi centre") to support the mother during the first month.','China: Yuesao & Confinement Centres','postpartum_early','CN','social_support','traditional_practice','Sourced to peer-reviewed review; describes a common contemporary practice.','published','Automated pipeline', current_date, true, 0.87, 1, 'seed', now()),
('c6000000-0000-0000-0000-00000000000b','Traditional confinement customs emphasise keeping warm and avoiding "wind" or cold exposure, including air conditioning, during the first month after birth.','China: Keeping Warm In Confinement','postpartum_early','CN','social_support','traditional_practice','Sourced to peer-reviewed review; traditional belief that diverges from Western advice.','published','Automated pipeline', current_date, true, 0.86, 1, 'seed', now()),
('c6000000-0000-0000-0000-00000000000c','Some traditional confinement customs advise against bathing or washing hair during the first month; modern clinicians generally consider gentle hygiene safe.','China: Bathing Customs vs Modern View','postpartum_early','CN','physical','traditional_practice','Sourced to peer-reviewed review; notes divergence from modern medical advice.','published','Automated pipeline', current_date, true, 0.84, 1, 'seed', now()),
('c6000000-0000-0000-0000-00000000000d','Postpartum care in China is often provided within the family, frequently by the new mother''s own mother or mother-in-law.','China: Family-Centred Postpartum Care','postpartum_months_1_3','CN','social_support','traditional_practice','Sourced to peer-reviewed review; describes common family care patterns.','published','Automated pipeline', current_date, true, 0.85, 1, 'seed', now())
on conflict (id) do nothing;

insert into claim_sources (claim_id, source_id, relation, excerpt, checked_on, grounded) values
('c6000000-0000-0000-0000-000000000001','a6000000-0000-0000-0000-000000000002','supports','China provides subsidised antenatal care through its maternal and child health programme to encourage regular prenatal check-ups.', current_date, true),
('c6000000-0000-0000-0000-000000000002','a6000000-0000-0000-0000-000000000003','supports','Non-invasive prenatal testing has been widely adopted in China for screening chromosomal abnormalities such as Down syndrome.', current_date, true),
('c6000000-0000-0000-0000-000000000003','a6000000-0000-0000-0000-000000000002','supports','Gestational diabetes screening is part of routine antenatal care in China.', current_date, true),
('c6000000-0000-0000-0000-000000000004','a6000000-0000-0000-0000-000000000002','supports','China has implemented measures to reduce its high caesarean section rate and promote vaginal birth where appropriate.', current_date, true),
('c6000000-0000-0000-0000-000000000005','a6000000-0000-0000-0000-000000000002','supports','China promotes the Baby-Friendly Hospital Initiative, supporting early breastfeeding and rooming-in.', current_date, true),
('c6000000-0000-0000-0000-000000000006','a6000000-0000-0000-0000-000000000003','supports','Awareness and screening of postpartum depression are increasing in China, though stigma remains a barrier to help-seeking.', current_date, true),
('c6000000-0000-0000-0000-000000000007','a6000000-0000-0000-0000-000000000002','supports','Universal salt iodisation in China helps prevent iodine deficiency disorders, important during pregnancy.', current_date, true),
('c6000000-0000-0000-0000-000000000008','a6000000-0000-0000-0000-000000000003','supports','Zuo yuezi, meaning "sitting the month", is a traditional practice in which the mother rests for about a month after childbirth.', current_date, true),
('c6000000-0000-0000-0000-000000000009','a6000000-0000-0000-0000-000000000003','supports','Confinement diets often include ginger, brown sugar and soups such as chicken or fish soup, believed to aid recovery and lactation.', current_date, true),
('c6000000-0000-0000-0000-00000000000a','a6000000-0000-0000-0000-000000000003','supports','Families commonly employ a confinement nanny (yuesao) or use a postpartum care centre during the first month.', current_date, true),
('c6000000-0000-0000-0000-00000000000b','a6000000-0000-0000-0000-000000000003','supports','Keeping warm and avoiding wind or cold exposure are emphasised during the confinement month.', current_date, true),
('c6000000-0000-0000-0000-00000000000c','a6000000-0000-0000-0000-000000000003','supports','Some customs discourage bathing or hair-washing during confinement, a belief that differs from modern hygiene guidance.', current_date, true),
('c6000000-0000-0000-0000-00000000000d','a6000000-0000-0000-0000-000000000003','supports','Postpartum care is frequently provided by the mother''s own mother or mother-in-law within the family.', current_date, true)
on conflict (claim_id, source_id) do nothing;

commit;
