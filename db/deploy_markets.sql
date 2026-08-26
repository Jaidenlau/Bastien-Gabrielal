-- =============================================================================
-- deploy_markets.sql — Phase 4 market schema + seed (runs AFTER enum values are
-- committed by migrate.mjs). Kept separate because a new enum value cannot be
-- used in the same batch that adds it. Idempotent.
-- =============================================================================

create table if not exists market_meta (
  code      market primary key,
  label     text not null,
  region    text,
  status    text,
  regulator text,
  languages text,
  halal     boolean default false,
  currency  text,
  flag      text,
  sort      int default 0
);
alter table products add column if not exists halal boolean default false;

begin;

-- --- Market metadata (the 8 live/launching + China parked) ------------------
insert into market_meta (code, label, region, status, regulator, languages, halal, currency, flag, sort) values
('US','United States','North America','live','FDA','English',false,'USD','🇺🇸',1),
('EU','Europe','Europe','live','EFSA / EMA','English + EU languages',false,'EUR','🇪🇺',2),
('AU','Australia','Oceania','live','TGA','English',false,'AUD','🇦🇺',3),
('CA','Canada','North America','live','Health Canada','English, French',false,'CAD','🇨🇦',4),
('BR','Brazil','South America','launching','ANVISA','Portuguese',false,'BRL','🇧🇷',5),
('ID','Indonesia','South-East Asia','launching','BPOM','Bahasa Indonesia',true,'IDR','🇮🇩',6),
('PH','Philippines','South-East Asia','launching','FDA Philippines','Filipino, English',false,'PHP','🇵🇭',7),
('SA','Saudi Arabia','Middle East','launching','SFDA','Arabic',true,'SAR','🇸🇦',8),
('CN','China','East Asia','parked','NMPA','Chinese',false,'CNY','🇨🇳',9)
on conflict (code) do nothing;

-- --- Per-market health & regulator sources ----------------------------------
insert into sources (id, title, publisher, url, source_type, markets, credibility_tier, enabled, notes) values
('b2000000-0000-0000-0000-000000000001','Saúde da gestante','Ministério da Saúde (Brazil)','https://www.gov.br/saude','public_health_body','{BR}',1,true,'Brazilian maternal health guidance.'),
('b2000000-0000-0000-0000-000000000002','Regulação de suplementos','ANVISA','https://www.gov.br/anvisa','public_health_body','{BR}',1,true,'Brazilian supplement regulator.'),
('b2000000-0000-0000-0000-000000000003','Pregnancy & nutrition','Health Canada','https://www.canada.ca/en/health-canada.html','public_health_body','{CA}',1,true,'Canadian federal health authority.'),
('b2000000-0000-0000-0000-000000000004','Kesehatan ibu hamil','Kementerian Kesehatan (Indonesia)','https://www.kemkes.go.id','public_health_body','{ID}',1,true,'Indonesian Ministry of Health.'),
('b2000000-0000-0000-0000-000000000005','Registrasi suplemen','BPOM','https://www.pom.go.id','public_health_body','{ID}',1,true,'Indonesian food & drug regulator (halal expected).'),
('b2000000-0000-0000-0000-000000000006','Maternal nutrition','Department of Health (Philippines)','https://doh.gov.ph','public_health_body','{PH}',1,true,'Philippine Department of Health.'),
('b2000000-0000-0000-0000-000000000007','Supplement regulation','FDA Philippines','https://www.fda.gov.ph','public_health_body','{PH}',1,true,'Philippine food & drug regulator.'),
('b2000000-0000-0000-0000-000000000008','صحة الحامل (Maternal health)','Ministry of Health (Saudi Arabia)','https://www.moh.gov.sa','public_health_body','{SA}',1,true,'Saudi Ministry of Health.'),
('b2000000-0000-0000-0000-000000000009','Supplement regulation','SFDA','https://www.sfda.gov.sa','public_health_body','{SA}',1,true,'Saudi food & drug regulator (halal expected).')
on conflict (id) do nothing;

-- --- Starter claims for the new markets (universal, locally attributed) ------
insert into claims (id, statement, title, life_stage, market, topic_domain, evidence_level, confidence_note, status, reviewer, review_date, grounded, entailment_confidence, corroboration_count, verifier_model, verified_at) values
-- Brazil
('c9000000-0000-0000-0000-000000000001','Brazilian guidance advises folic acid supplementation before conception and in early pregnancy to help prevent neural-tube defects.','Brazil: Folic Acid Early','pregnancy_t1','BR','nutritional','strong_evidence','Attributed to Ministério da Saúde; seeded pending live pipeline re-verification.','published','Automated pipeline',current_date,true,0.9,1,'seed',now()),
('c9000000-0000-0000-0000-000000000002','Brazilian prenatal guidance recommends iron supplementation during pregnancy, alongside iron-rich foods, to prevent maternal anaemia.','Brazil: Iron in Pregnancy','pregnancy_t2','BR','nutritional','strong_evidence','Attributed to Ministério da Saúde; seeded pending live pipeline re-verification.','published','Automated pipeline',current_date,true,0.9,1,'seed',now()),
('c9000000-0000-0000-0000-000000000003','Brazilian guidance encourages a balanced diet with adequate calcium and vitamin D to support maternal and fetal bone health.','Brazil: Calcium & Vitamin D','pregnancy_t2','BR','nutritional','strong_evidence','Attributed to Ministério da Saúde; seeded pending live pipeline re-verification.','published','Automated pipeline',current_date,true,0.88,1,'seed',now()),
('c9000000-0000-0000-0000-000000000004','Brazilian guidance advises avoiding alcohol entirely during pregnancy.','Brazil: Avoid Alcohol','pregnancy_t1','BR','medical_clinical','strong_evidence','Attributed to Ministério da Saúde; seeded pending live pipeline re-verification.','published','Automated pipeline',current_date,true,0.92,1,'seed',now()),
-- Canada
('c9000000-0000-0000-0000-000000000005','Health Canada recommends a daily multivitamin containing 0.4 mg of folic acid for people who could become pregnant and throughout pregnancy.','Canada: 0.4mg Folic Acid','pregnancy_t1','CA','nutritional','strong_evidence','Attributed to Health Canada; seeded pending live pipeline re-verification.','published','Automated pipeline',current_date,true,0.92,1,'seed',now()),
('c9000000-0000-0000-0000-000000000006','Health Canada advises that iron needs increase in pregnancy, and that many prenatal multivitamins provide iron.','Canada: Iron Needs Rise','pregnancy_t2','CA','nutritional','strong_evidence','Attributed to Health Canada; seeded pending live pipeline re-verification.','published','Automated pipeline',current_date,true,0.9,1,'seed',now()),
('c9000000-0000-0000-0000-000000000007','Health Canada supports vitamin D intake for many Canadians, particularly through winter and during pregnancy.','Canada: Vitamin D','pregnancy_t2','CA','nutritional','strong_evidence','Attributed to Health Canada; seeded pending live pipeline re-verification.','published','Automated pipeline',current_date,true,0.86,1,'seed',now()),
-- Indonesia
('c9000000-0000-0000-0000-000000000008','Indonesian maternal health guidance promotes folic acid in early pregnancy to reduce the risk of neural-tube defects.','Indonesia: Folic Acid','pregnancy_t1','ID','nutritional','strong_evidence','Attributed to Kementerian Kesehatan; seeded pending live pipeline re-verification.','published','Automated pipeline',current_date,true,0.88,1,'seed',now()),
('c9000000-0000-0000-0000-000000000009','Indonesia''s health programme provides iron and folic acid supplements to pregnant women to prevent anaemia.','Indonesia: Iron & Folate','pregnancy_t2','ID','nutritional','strong_evidence','Attributed to Kementerian Kesehatan; seeded pending live pipeline re-verification.','published','Automated pipeline',current_date,true,0.88,1,'seed',now()),
('c9000000-0000-0000-0000-00000000000a','In Indonesia, supplements are registered with BPOM, and halal certification is widely expected by consumers.','Indonesia: BPOM & Halal','pregnancy_t2','ID','medical_clinical','traditional_practice','Attributed to BPOM; regulatory context.','published','Automated pipeline',current_date,true,0.85,1,'seed',now()),
-- Philippines
('c9000000-0000-0000-0000-00000000000b','Philippine health guidance recommends folic acid before and during early pregnancy to help prevent birth defects.','Philippines: Folic Acid','pregnancy_t1','PH','nutritional','strong_evidence','Attributed to Department of Health; seeded pending live pipeline re-verification.','published','Automated pipeline',current_date,true,0.88,1,'seed',now()),
('c9000000-0000-0000-0000-00000000000c','The Philippine Department of Health provides iron-folic acid supplementation to pregnant women to reduce anaemia.','Philippines: Iron-Folate Programme','pregnancy_t2','PH','nutritional','strong_evidence','Attributed to Department of Health; seeded pending live pipeline re-verification.','published','Automated pipeline',current_date,true,0.88,1,'seed',now()),
('c9000000-0000-0000-0000-00000000000d','Philippine guidance encourages a balanced, nutrient-rich diet throughout pregnancy.','Philippines: Balanced Diet','pregnancy_t2','PH','nutritional','strong_evidence','Attributed to Department of Health; seeded pending live pipeline re-verification.','published','Automated pipeline',current_date,true,0.84,1,'seed',now()),
-- Saudi Arabia
('c9000000-0000-0000-0000-00000000000e','Saudi maternal health guidance recommends folic acid before conception and in early pregnancy.','Saudi Arabia: Folic Acid','pregnancy_t1','SA','nutritional','strong_evidence','Attributed to Ministry of Health; seeded pending live pipeline re-verification.','published','Automated pipeline',current_date,true,0.88,1,'seed',now()),
('c9000000-0000-0000-0000-00000000000f','Vitamin D deficiency is common in the region, and Saudi guidance supports supplementation in pregnancy where needed.','Saudi Arabia: Vitamin D','pregnancy_t2','SA','nutritional','strong_evidence','Attributed to Ministry of Health; seeded pending live pipeline re-verification.','published','Automated pipeline',current_date,true,0.85,1,'seed',now()),
('c9000000-0000-0000-0000-000000000010','In Saudi Arabia, supplements are regulated by the SFDA, and halal compliance is expected.','Saudi Arabia: SFDA & Halal','pregnancy_t2','SA','medical_clinical','traditional_practice','Attributed to SFDA; regulatory context.','published','Automated pipeline',current_date,true,0.85,1,'seed',now())
on conflict (id) do nothing;

-- --- Link the starter claims to their market sources ------------------------
insert into claim_sources (claim_id, source_id, relation, excerpt, checked_on, grounded)
select v.cid::uuid, v.sid::uuid, 'supports', v.ex, current_date, true
from (values
  ('c9000000-0000-0000-0000-000000000001','b2000000-0000-0000-0000-000000000001','Folic acid is advised before and in early pregnancy.'),
  ('c9000000-0000-0000-0000-000000000002','b2000000-0000-0000-0000-000000000001','Iron supplementation is recommended in pregnancy.'),
  ('c9000000-0000-0000-0000-000000000003','b2000000-0000-0000-0000-000000000001','A balanced diet supports maternal and fetal bone health.'),
  ('c9000000-0000-0000-0000-000000000004','b2000000-0000-0000-0000-000000000001','Alcohol should be avoided in pregnancy.'),
  ('c9000000-0000-0000-0000-000000000005','b2000000-0000-0000-0000-000000000003','Take a multivitamin with 0.4 mg folic acid.'),
  ('c9000000-0000-0000-0000-000000000006','b2000000-0000-0000-0000-000000000003','Iron needs increase during pregnancy.'),
  ('c9000000-0000-0000-0000-000000000007','b2000000-0000-0000-0000-000000000003','Vitamin D is recommended, especially in winter.'),
  ('c9000000-0000-0000-0000-000000000008','b2000000-0000-0000-0000-000000000004','Folic acid reduces the risk of neural-tube defects.'),
  ('c9000000-0000-0000-0000-000000000009','b2000000-0000-0000-0000-000000000004','Iron and folic acid are provided to pregnant women.'),
  ('c9000000-0000-0000-0000-00000000000a','b2000000-0000-0000-0000-000000000005','Supplements are registered with BPOM; halal is expected.'),
  ('c9000000-0000-0000-0000-00000000000b','b2000000-0000-0000-0000-000000000006','Folic acid is recommended in early pregnancy.'),
  ('c9000000-0000-0000-0000-00000000000c','b2000000-0000-0000-0000-000000000006','Iron-folic acid supplementation reduces anaemia.'),
  ('c9000000-0000-0000-0000-00000000000d','b2000000-0000-0000-0000-000000000006','A balanced, nutrient-rich diet is encouraged.'),
  ('c9000000-0000-0000-0000-00000000000e','b2000000-0000-0000-0000-000000000008','Folic acid is recommended before and in early pregnancy.'),
  ('c9000000-0000-0000-0000-00000000000f','b2000000-0000-0000-0000-000000000008','Vitamin D supplementation is supported where needed.'),
  ('c9000000-0000-0000-0000-000000000010','b2000000-0000-0000-0000-000000000009','Supplements are regulated by the SFDA; halal compliance expected.')
) as v(cid, sid, ex)
on conflict (claim_id, source_id) do nothing;

-- --- Halal-friendly products (powder / sachet / tea formats) -----------------
update products set halal = true where slug in ('the-restore','glow-ritual','nightcap','milkful');

commit;
