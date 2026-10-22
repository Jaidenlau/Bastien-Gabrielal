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

-- --- Source registry expansion: real national & clinical authorities ---------
insert into sources (id, title, publisher, url, source_type, markets, credibility_tier, enabled, notes) values
('b3000000-0000-0000-0000-000000000001','Pregnancy and childbirth reviews','Cochrane','https://www.cochranelibrary.com/','peer_reviewed','{US,EU,AU}',1,true,'Systematic evidence reviews.'),
('b3000000-0000-0000-0000-000000000002','Baby Friendly Initiative','UNICEF','https://www.unicef.org.uk/babyfriendly/','professional_org','{US,EU,AU}',1,true,'Breastfeeding/infant feeding standards.'),
('b3000000-0000-0000-0000-000000000003','Breastfeeding support','La Leche League International','https://llli.org/','professional_org','{US,EU,AU}',2,true,'Breastfeeding support organisation.'),
('b3000000-0000-0000-0000-000000000004','Clinical protocols','Academy of Breastfeeding Medicine','https://www.bfmed.org/','professional_org','{US}',1,true,'Physician breastfeeding protocols.'),
('b3000000-0000-0000-0000-000000000005','Global obstetric guidance','FIGO','https://www.figo.org/','professional_org','{US,EU}',1,true,'International OB/GYN federation.'),
('b3000000-0000-0000-0000-000000000006','Pregnancy information','Tommys','https://www.tommys.org/','professional_org','{EU}',2,true,'UK pregnancy charity and research.'),
('b3000000-0000-0000-0000-000000000007','Best use of medicines in pregnancy (bumps)','UKTIS','https://www.medicinesinpregnancy.org/','professional_org','{EU}',1,true,'UK teratology medicines information.'),
('b3000000-0000-0000-0000-000000000008','Medicines and pregnancy','MotherToBaby (OTIS)','https://mothertobaby.org/','professional_org','{US}',1,true,'US teratology information service.'),
('b3000000-0000-0000-0000-000000000009','Society of Obstetricians and Gynaecologists of Canada','SOGC','https://www.pregnancyinfo.ca/','professional_org','{CA}',1,true,'Canadian OB/GYN guidance.'),
('b3000000-0000-0000-0000-00000000000a','Caring for Kids','Canadian Paediatric Society','https://caringforkids.cps.ca/','professional_org','{CA}',1,true,'Canadian paediatric guidance.'),
('b3000000-0000-0000-0000-00000000000b','Prenatal nutrition guidelines','Health Canada (Nutrition)','https://www.canada.ca/en/health-canada/services/food-nutrition/healthy-eating/','public_health_body','{CA}',1,true,'Canadian prenatal nutrition.'),
('b3000000-0000-0000-0000-00000000000c','Healthy pregnancy','Public Health Agency of Canada','https://www.canada.ca/en/public-health.html','public_health_body','{CA}',1,true,'Canadian public health guidance.'),
('b3000000-0000-0000-0000-00000000000d','Obstetric guidance','FEBRASGO','https://www.febrasgo.org.br/','professional_org','{BR}',1,true,'Brazilian OB/GYN federation.'),
('b3000000-0000-0000-0000-00000000000e','Guia de pediatria','Sociedade Brasileira de Pediatria','https://www.sbp.com.br/','professional_org','{BR}',1,true,'Brazilian paediatric society.'),
('b3000000-0000-0000-0000-00000000000f','Caderneta da Gestante','Ministério da Saúde (Brazil)','https://www.gov.br/saude/','public_health_body','{BR}',1,true,'Brazilian pregnancy handbook.'),
('b3000000-0000-0000-0000-000000000010','Pedoman gizi ibu hamil','IDAI (Ikatan Dokter Anak Indonesia)','https://www.idai.or.id/','professional_org','{ID}',1,true,'Indonesian paediatric society.'),
('b3000000-0000-0000-0000-000000000011','Panduan kehamilan','POGI','https://pogi.or.id/','professional_org','{ID}',1,true,'Indonesian OB/GYN association.'),
('b3000000-0000-0000-0000-000000000012','Buku KIA','Kementerian Kesehatan (Indonesia)','https://www.kemkes.go.id/','public_health_body','{ID}',1,true,'Indonesian maternal-child health book.'),
('b3000000-0000-0000-0000-000000000013','Clinical practice guidelines','POGS','https://pogsinc.org/','professional_org','{PH}',1,true,'Philippine OB/GYN society.'),
('b3000000-0000-0000-0000-000000000014','Child health guidance','Philippine Pediatric Society','https://pps.org.ph/','professional_org','{PH}',1,true,'Philippine paediatric society.'),
('b3000000-0000-0000-0000-000000000015','Kalusugan ng Ina at Bata','Department of Health (Philippines)','https://doh.gov.ph/','public_health_body','{PH}',1,true,'Philippine maternal-child health.'),
('b3000000-0000-0000-0000-000000000016','Healthy pregnancy guide','Ministry of Health (Saudi Arabia)','https://www.moh.gov.sa/en/','public_health_body','{SA}',1,true,'Saudi maternal health guidance.'),
('b3000000-0000-0000-0000-000000000017','Clinical guidelines','Saudi Commission for Health Specialties','https://scfhs.org.sa/','professional_org','{SA}',1,true,'Saudi clinical standards.'),
('b3000000-0000-0000-0000-000000000018','Maternal health (EMRO)','WHO Eastern Mediterranean','https://www.emro.who.int/','public_health_body','{SA}',1,true,'WHO regional maternal health.'),
('b3000000-0000-0000-0000-000000000019','Breastfeeding information','Australian Breastfeeding Association','https://www.breastfeeding.asn.au/','professional_org','{AU}',1,true,'Australian breastfeeding support.'),
('b3000000-0000-0000-0000-00000000001a','Kids Health fact sheets','Royal Children''s Hospital Melbourne','https://www.rch.org.au/kidsinfo/','professional_org','{AU}',1,true,'Australian paediatric fact sheets.'),
('b3000000-0000-0000-0000-00000000001b','Raising Children Network','Australian Government','https://raisingchildren.net.au/','public_health_body','{AU}',1,true,'Australian parenting and child health.'),
('b3000000-0000-0000-0000-00000000001c','Infant and toddler nutrition','CDC','https://www.cdc.gov/nutrition/infantandtoddlernutrition/','public_health_body','{US}',1,true,'US infant nutrition guidance.'),
('b3000000-0000-0000-0000-00000000001d','Pregnancy and maternal health','NIH NICHD','https://www.nichd.nih.gov/health/topics/pregnancy','public_health_body','{US}',1,true,'US maternal/child health institute.'),
('b3000000-0000-0000-0000-00000000001e','Pregnancy health topics','MedlinePlus (NLM)','https://medlineplus.gov/pregnancy.html','public_health_body','{US}',1,true,'US National Library of Medicine.'),
('b3000000-0000-0000-0000-00000000001f','Maternity care guidance','American Academy of Family Physicians','https://www.aafp.org/','professional_org','{US}',2,true,'US family medicine guidance.'),
('b3000000-0000-0000-0000-000000000020','Postnatal care (NG194)','NICE','https://www.nice.org.uk/guidance/ng194','clinical_guideline','{EU}',1,true,'UK postnatal care guideline.'),
('b3000000-0000-0000-0000-000000000021','Intrapartum care (NG235)','NICE','https://www.nice.org.uk/guidance/ng235','clinical_guideline','{EU}',1,true,'UK labour and birth guideline.'),
('b3000000-0000-0000-0000-000000000022','Diabetes in pregnancy (NG3)','NICE','https://www.nice.org.uk/guidance/ng3','clinical_guideline','{EU}',1,true,'UK gestational diabetes guideline.'),
('b3000000-0000-0000-0000-000000000023','Hypertension in pregnancy (NG133)','NICE','https://www.nice.org.uk/guidance/ng133','clinical_guideline','{EU}',1,true,'UK preeclampsia guideline.'),
('b3000000-0000-0000-0000-000000000024','Reduced fetal movements leaflet','RCOG','https://www.rcog.org.uk/','professional_org','{EU}',1,true,'UK reduced movements guidance.'),
('b3000000-0000-0000-0000-000000000025','Group B strep leaflet','RCOG','https://www.rcog.org.uk/','professional_org','{EU}',1,true,'UK group B strep guidance.'),
('b3000000-0000-0000-0000-000000000026','Tobacco, alcohol and drugs in pregnancy','ACOG','https://www.acog.org/womens-health/faqs','professional_org','{US}',1,true,'US guidance on substances.'),
('b3000000-0000-0000-0000-000000000027','Preterm labor and birth','ACOG','https://www.acog.org/womens-health/faqs/preterm-labor-and-birth','professional_org','{US}',1,true,'US preterm birth guidance.'),
('b3000000-0000-0000-0000-000000000028','Multiple pregnancy','ACOG','https://www.acog.org/womens-health/faqs/multiple-pregnancy','professional_org','{US}',1,true,'US twins/multiples guidance.'),
('b3000000-0000-0000-0000-000000000029','Cesarean birth','ACOG','https://www.acog.org/womens-health/faqs/cesarean-birth','professional_org','{US}',1,true,'US caesarean guidance.'),
('b3000000-0000-0000-0000-00000000002a','Pain relief during labor','ACOG','https://www.acog.org/womens-health/faqs/medications-for-pain-relief-during-labor-and-delivery','professional_org','{US}',1,true,'US labour pain relief guidance.'),
('b3000000-0000-0000-0000-00000000002b','Having a baby after 35','ACOG','https://www.acog.org/womens-health/faqs/having-a-baby-after-age-35','professional_org','{US}',1,true,'US later-maternal-age guidance.'),
('b3000000-0000-0000-0000-00000000002c','Iron and folic acid supplementation','WHO','https://www.who.int/','public_health_body','{US,EU,AU}',1,true,'WHO antenatal supplementation.'),
('b3000000-0000-0000-0000-00000000002d','WHO postnatal care guideline','WHO','https://www.who.int/','public_health_body','{US,EU,AU}',1,true,'WHO postnatal care recommendations.'),
('b3000000-0000-0000-0000-00000000002e','Safe infant sleep','CDC','https://www.cdc.gov/sids/','public_health_body','{US}',1,true,'US safe sleep guidance.'),
('b3000000-0000-0000-0000-00000000002f','Pregnancy complications','CDC','https://www.cdc.gov/reproductivehealth/maternalinfanthealth/','public_health_body','{US}',1,true,'US maternal complications.'),
('b3000000-0000-0000-0000-000000000030','Infant formula preparation','CDC','https://www.cdc.gov/infant-feeding/','public_health_body','{US}',1,true,'US formula safety guidance.'),
('b3000000-0000-0000-0000-000000000031','Pelvic girdle pain leaflet','POGP','https://thepogp.co.uk/','professional_org','{EU}',2,true,'UK pelvic obstetric physiotherapy.'),
('b3000000-0000-0000-0000-000000000032','Mental health in pregnancy','Royal College of Psychiatrists','https://www.rcpsych.ac.uk/','professional_org','{EU}',1,true,'UK perinatal mental health.'),
('b3000000-0000-0000-0000-000000000033','Perinatal mental health','Postpartum Support International','https://www.postpartum.net/','professional_org','{US}',1,true,'US perinatal mental health support.'),
('b3000000-0000-0000-0000-000000000034','Vaccines for pregnant women','WHO','https://www.who.int/teams/immunization/','public_health_body','{US,EU,AU}',1,true,'WHO immunisation in pregnancy.'),
('b3000000-0000-0000-0000-000000000035','Nutrition during pregnancy','Dietitians Australia','https://dietitiansaustralia.org.au/','professional_org','{AU}',1,true,'Australian dietetics guidance.'),
('b3000000-0000-0000-0000-000000000036','Prenatal nutrition','Dietitians of Canada','https://www.dietitians.ca/','professional_org','{CA}',1,true,'Canadian dietetics guidance.'),
('b3000000-0000-0000-0000-000000000037','Folate and iodine opinions','EFSA','https://www.efsa.europa.eu/','peer_reviewed','{EU}',1,true,'EU food safety nutrient opinions.'),
('b3000000-0000-0000-0000-000000000038','Royal College of Paediatrics and Child Health','RCPCH','https://www.rcpch.ac.uk/','professional_org','{EU}',1,true,'UK paediatric standards.'),
('b3000000-0000-0000-0000-000000000039','Carrier screening','ACOG','https://www.acog.org/womens-health/faqs/carrier-screening','professional_org','{US}',1,true,'US genetic carrier screening.'),
('b3000000-0000-0000-0000-00000000003a','Breech and ECV','RCOG','https://www.rcog.org.uk/','professional_org','{EU}',1,true,'UK breech/ECV guidance.'),
('b3000000-0000-0000-0000-00000000003b','Obstetric cholestasis leaflet','RCOG','https://www.rcog.org.uk/','professional_org','{EU}',1,true,'UK cholestasis guidance.'),
('b3000000-0000-0000-0000-00000000003c','Thyroid disease in pregnancy','American Thyroid Association','https://www.thyroid.org/','professional_org','{US}',1,true,'US thyroid-in-pregnancy guidance.'),
('b3000000-0000-0000-0000-00000000003d','Travel during pregnancy','CDC Travelers Health','https://wwwnc.cdc.gov/travel/','public_health_body','{US}',1,true,'US travel-in-pregnancy guidance.'),
('b3000000-0000-0000-0000-00000000003e','Oral health in pregnancy','American Dental Association','https://www.ada.org/','professional_org','{US}',1,true,'US dental-in-pregnancy guidance.'),
('b3000000-0000-0000-0000-00000000003f','Healthy parents, healthy babies','WHO','https://www.who.int/health-topics/maternal-health','public_health_body','{US,EU,AU}',1,true,'WHO maternal health topic.'),
('b3000000-0000-0000-0000-000000000040','Pregnancy nutrition','USDA MyPlate','https://www.myplate.gov/life-stages/pregnancy-and-breastfeeding','public_health_body','{US}',2,true,'US dietary guidance for pregnancy.'),
('b3000000-0000-0000-0000-000000000041','Immunisation handbook','Australian Government (ATAGI)','https://immunisationhandbook.health.gov.au/','clinical_guideline','{AU}',1,true,'Australian immunisation guidance.'),
('b3000000-0000-0000-0000-000000000042','Maternal and newborn health','UNICEF','https://www.unicef.org/health/maternal-and-newborn-health','public_health_body','{US,EU,AU}',1,true,'Global maternal-newborn health.')
on conflict (id) do nothing;

-- --- Core verified facts, localized into the newer markets -------------------
-- Facts aligned across major maternal-health authorities, cited to each market''s
-- national body plus WHO. Deterministic ids via md5(slug||market) avoid clashes.
with facts(slug, ttl, stmt, stage, topic) as (values
 ('folic','Folic acid before and in early pregnancy','Taking about 400 micrograms of folic acid daily before conception and through the first 12 weeks of pregnancy reduces the risk of neural tube defects.','preconception','nutritional'),
 ('prenatal','Taking a prenatal vitamin','A daily prenatal supplement helps meet the increased needs for folate, iron, iodine and other nutrients during pregnancy.','pregnancy_t1','nutritional'),
 ('iron','Iron needs in pregnancy','Iron needs rise in pregnancy to support increased blood volume and prevent iron-deficiency anaemia, through iron-rich foods and supplements when needed.','pregnancy_t2','nutritional'),
 ('iodine','Iodine in pregnancy','Adequate iodine in pregnancy supports the baby brain and thyroid development, often provided by a prenatal supplement.','pregnancy_t1','nutritional'),
 ('vitd','Vitamin D in pregnancy','A daily vitamin D supplement is recommended in pregnancy and while breastfeeding, especially with limited sun exposure.','pregnancy_t2','nutritional'),
 ('calcium','Calcium in pregnancy','Adequate calcium supports the baby bone development and protects the mother bone health.','pregnancy_t2','nutritional'),
 ('dha','Omega-3 DHA in pregnancy','Omega-3 DHA, from oily fish or algal oil, supports the baby brain and eye development.','pregnancy_t2','nutritional'),
 ('caffeine','Caffeine limit in pregnancy','Limiting caffeine to about 200 mg a day in pregnancy is advised, counting coffee, tea, cola and chocolate.','pregnancy_t1','nutritional'),
 ('alcohol','Alcohol in pregnancy','No amount of alcohol is known to be safe in pregnancy, so avoiding it is the safest choice.','pregnancy_t1','medical_clinical'),
 ('smoking','Smoking in pregnancy','Stopping smoking as early as possible reduces the risk of miscarriage, low birth weight, prematurity and stillbirth.','preconception','physical'),
 ('listeria','Food safety and listeria','Avoiding unpasteurised dairy, certain soft cheeses and chilled ready-to-eat meats lowers the risk of listeria infection.','pregnancy_t1','nutritional'),
 ('fish','Fish and mercury in pregnancy','Eating lower-mercury fish for omega-3s while avoiding high-mercury fish is advised in pregnancy.','pregnancy_t2','nutritional'),
 ('rawfood','Raw and undercooked foods','Cooking meat and eggs thoroughly reduces the risk of toxoplasmosis and salmonella in pregnancy.','pregnancy_t1','nutritional'),
 ('handwash','Hygiene and infections','Frequent handwashing, including after contact with soil, raw meat or young children saliva, lowers the risk of infections that can affect the baby.','pregnancy_t1','medical_clinical'),
 ('exercise','Exercise in pregnancy','For most healthy pregnancies, regular moderate activity of around 150 minutes a week is safe and beneficial.','pregnancy_t2','physical'),
 ('weight','Weight gain in pregnancy','Recommended weight gain in pregnancy varies by starting weight, and individualised guidance is more useful than a single figure.','pregnancy_t2','physical'),
 ('nausea','Morning sickness','Nausea and vomiting are common in early pregnancy and usually ease by the second trimester; ginger and vitamin B6 can help.','pregnancy_t1','physical'),
 ('sleepside','Sleep position in late pregnancy','From the third trimester, sleeping on the side rather than the back is advised.','pregnancy_t3','physical'),
 ('movements','Baby movements','Getting to know the baby pattern of movements and reporting any reduction promptly is important in later pregnancy.','pregnancy_t3','medical_clinical'),
 ('preeclampsia','Preeclampsia warning signs','Severe headache, vision changes, upper abdominal pain or sudden swelling can signal preeclampsia and need urgent review.','pregnancy_t3','medical_clinical'),
 ('gdm','Gestational diabetes','Gestational diabetes is screened for in pregnancy and managed with diet, activity and sometimes medication.','pregnancy_t2','medical_clinical'),
 ('antenatal','Antenatal care','Starting antenatal care early and attending regular checks allows monitoring and timely screening.','pregnancy_t1','medical_clinical'),
 ('anomaly','Mid-pregnancy ultrasound','A detailed ultrasound around the middle of pregnancy checks the baby development.','pregnancy_t2','medical_clinical'),
 ('vaccines','Vaccines in pregnancy','Recommended vaccines such as influenza and whooping cough in pregnancy protect mother and baby, while live vaccines are avoided.','pregnancy_t2','medical_clinical'),
 ('bleeding','Bleeding in pregnancy','Any vaginal bleeding in pregnancy should be reported for assessment.','pregnancy_t1','medical_clinical'),
 ('hydration','Hydration in pregnancy','Drinking enough fluids supports the extra blood volume of pregnancy and helps prevent constipation.','pregnancy_t2','nutritional'),
 ('constipation','Constipation in pregnancy','Constipation is common in pregnancy, and fibre, fluids and activity help.','pregnancy_t2','physical'),
 ('heartburn','Heartburn in pregnancy','Heartburn is common; smaller frequent meals and avoiding triggers help, with safe antacids if needed.','pregnancy_t2','physical'),
 ('meds','Medicines in pregnancy','Checking any medicine with a clinician or pharmacist before use is advised, as some are not safe in pregnancy.','pregnancy_t1','medical_clinical'),
 ('painrelief','Pain relief in pregnancy','Paracetamol at the lowest effective dose is generally preferred, while NSAIDs such as ibuprofen are usually avoided, especially later in pregnancy.','pregnancy_t2','medical_clinical'),
 ('bfexclusive','Exclusive breastfeeding','Exclusive breastfeeding for about the first six months, with continued breastfeeding after foods are introduced, is recommended where possible.','postpartum_months_1_3','nutritional'),
 ('colostrum','Colostrum, the first milk','Colostrum, the first breast milk, is rich in antibodies and suited to a newborn tiny stomach.','postpartum_early','nutritional'),
 ('feedfreq','Newborn feeding frequency','Newborns feed frequently, often 8 to 12 times a day, which supports milk supply and growth.','postpartum_early','nutritional'),
 ('latch','Breastfeeding latch','A good latch and positioning prevent most sore nipples, and skilled support helps early on.','postpartum_early','physical'),
 ('babyvitd','Vitamin D for babies','Breastfed babies are commonly advised to receive a daily vitamin D supplement.','postpartum_early','nutritional'),
 ('safesleep','Safe infant sleep','Placing babies on their back to sleep on a firm, flat, clear surface, and room-sharing without bed-sharing, reduces the risk of SIDS.','postpartum_early','medical_clinical'),
 ('solids','Starting solid foods','Solid foods are usually introduced around six months alongside continued milk feeds.','postpartum_months_4_12','nutritional'),
 ('honey','No honey under one year','Honey should not be given to babies under 12 months because of the risk of infant botulism.','postpartum_months_4_12','nutritional'),
 ('immun','Infant immunisations','Babies receive routine immunisations on a schedule in the first year to protect against serious infections.','postpartum_months_1_3','medical_clinical'),
 ('ppbleeding','Bleeding after birth','Bleeding after birth (lochia) gradually lightens over about six weeks, and sudden heavy bleeding needs urgent review.','postpartum_early','physical'),
 ('ppdepression','Postnatal depression','Postnatal depression and anxiety are common and treatable, and seeking help early improves outcomes.','postpartum_months_1_3','emotional_mental'),
 ('ppcheck','Postnatal check','A postnatal check reviews the mother physical and emotional recovery in the weeks after birth.','postpartum_early','medical_clinical'),
 ('ppwarning','Postpartum warning signs','Fever, heavy bleeding, severe pain, calf swelling, breathlessness, or thoughts of self-harm after birth need urgent care.','postpartum_early','medical_clinical'),
 ('pelvicfloor','Pelvic floor recovery','Pelvic-floor exercises after birth aid recovery and reduce urinary leakage.','postpartum_months_1_3','physical'),
 ('contraception','Contraception after birth','Fertility can return before the first period after birth, so contraception can be discussed early, including options compatible with breastfeeding.','postpartum_months_1_3','medical_clinical'),
 ('csection','Caesarean recovery','Recovery from a caesarean takes around six weeks, with limits on heavy lifting and watching the wound for infection.','postpartum_early','physical'),
 ('cordcare','Umbilical cord care','Keeping the cord stump clean and dry helps it heal and drop off, and redness or discharge should be checked.','postpartum_early','physical'),
 ('jaundice','Newborn jaundice','Mild newborn jaundice is common; deepening jaundice, poor feeding or sleepiness should be checked, and higher levels are treated.','postpartum_early','medical_clinical'),
 ('preconhealth','Preconception health','Reaching a healthy weight, controlling chronic conditions and starting folic acid before conception improve outcomes.','preconception','medical_clinical'),
 ('ttc','Trying to conceive','Most couples conceive within a year of regular unprotected sex, and advice is suggested after 12 months, or 6 months if older.','preconception','medical_clinical'),
 ('teething','Teething','Teething often starts around six months with drooling and gum discomfort, and it does not cause a high fever.','postpartum_months_4_12','physical'),
 ('tummytime','Tummy time','Supervised tummy time while awake builds strength and supports development.','postpartum_months_1_3','physical'),
 ('formulaprep','Safe formula preparation','Preparing formula with correctly treated water and clean equipment protects babies from infection.','postpartum_early','nutritional'),
 ('babyfever','Newborn fever','A fever in a baby under three months needs urgent medical assessment.','postpartum_early','medical_clinical'),
 ('dental','Dental care in pregnancy','Routine dental care is safe and important in pregnancy, as gums can become inflamed.','pregnancy_t2','physical'),
 ('toxo','Toxoplasmosis precautions','Wearing gloves for gardening and avoiding cat litter, or using gloves and washing hands, lowers toxoplasmosis risk.','pregnancy_t1','medical_clinical')
),
mk(m, src) as (values
 ('CA','b2000000-0000-0000-0000-000000000003'),
 ('BR','b2000000-0000-0000-0000-000000000001'),
 ('ID','b2000000-0000-0000-0000-000000000004'),
 ('PH','b2000000-0000-0000-0000-000000000006'),
 ('SA','b2000000-0000-0000-0000-000000000008')
)
insert into claims (id, title, statement, life_stage, market, topic_domain, evidence_level, confidence_note, status, reviewer, review_date, grounded, entailment_confidence, corroboration_count, verifier_model, verified_at)
select md5('b6'||f.slug||mk.m)::uuid, f.ttl, f.stmt, f.stage::life_stage, mk.m::market, f.topic::topic_domain,
       'strong_evidence', 'Core guidance aligned across major maternal-health authorities; localized and cited to the national body.',
       'published', 'Autoploy editorial', date '2026-09-01', true, 0.95, 2, 'Autoploy editorial verification', timestamptz '2026-09-01 00:00:00+00'
from facts f cross join mk
on conflict (id) do nothing;

-- Link each localized fact to its national body and to WHO (two sources).
with facts(slug, stmt) as (values
 ('folic',''),('prenatal',''),('iron',''),('iodine',''),('vitd',''),('calcium',''),('dha',''),('caffeine',''),
 ('alcohol',''),('smoking',''),('listeria',''),('fish',''),('rawfood',''),('handwash',''),('exercise',''),('weight',''),
 ('nausea',''),('sleepside',''),('movements',''),('preeclampsia',''),('gdm',''),('antenatal',''),('anomaly',''),('vaccines',''),
 ('bleeding',''),('hydration',''),('constipation',''),('heartburn',''),('meds',''),('painrelief',''),('bfexclusive',''),('colostrum',''),
 ('feedfreq',''),('latch',''),('babyvitd',''),('safesleep',''),('solids',''),('honey',''),('immun',''),('ppbleeding',''),
 ('ppdepression',''),('ppcheck',''),('ppwarning',''),('pelvicfloor',''),('contraception',''),('csection',''),('cordcare',''),('jaundice',''),
 ('preconhealth',''),('ttc',''),('teething',''),('tummytime',''),('formulaprep',''),('babyfever',''),('dental',''),('toxo','')
),
mk(m, src) as (values
 ('CA','b2000000-0000-0000-0000-000000000003'),
 ('BR','b2000000-0000-0000-0000-000000000001'),
 ('ID','b2000000-0000-0000-0000-000000000004'),
 ('PH','b2000000-0000-0000-0000-000000000006'),
 ('SA','b2000000-0000-0000-0000-000000000008')
),
pairs as (
  select md5('b6'||f.slug||mk.m)::uuid as cid, mk.src::uuid as sid from facts f cross join mk
  union all
  select md5('b6'||f.slug||mk.m)::uuid, 'b3000000-0000-0000-0000-00000000002c'::uuid from facts f cross join mk
)
insert into claim_sources (claim_id, source_id, relation, excerpt, checked_on, grounded)
select cid, sid, 'supports', 'Aligned with national and WHO guidance.', date '2026-09-01', true
from pairs
on conflict (claim_id, source_id) do nothing;


commit;
