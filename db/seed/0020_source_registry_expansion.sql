-- =============================================================================
-- 0020_source_registry_expansion.sql — grow the trusted-source registry (ADDITIVE)
-- =============================================================================
-- Adds 35 real, authoritative pregnancy & postpartum publishers across the four
-- markets to the registry — the editorial list the ingest pipeline draws from.
-- These are registry entries (publisher, URL, type, market, tier); claims are
-- attached when the console/pipeline ingests from them. Deterministic ids →
-- safe to re-run.
-- =============================================================================
begin;

insert into sources (id, title, publisher, url, source_type, markets, credibility_tier, enabled, notes) values
-- United States
('f1000000-0000-0000-0000-000000000001','Pregnancy week by week','Mayo Clinic','https://www.mayoclinic.org/healthy-lifestyle/pregnancy-week-by-week','professional_org','{US}',2,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000002','Pregnancy','MedlinePlus (NIH)','https://medlineplus.gov/pregnancy.html','public_health_body','{US}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000003','Pregnancy & maternal health','NICHD (NIH)','https://www.nichd.nih.gov/health/topics/pregnancy','public_health_body','{US}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000004','Healthy Children','American Academy of Pediatrics','https://www.healthychildren.org','professional_org','{US}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000005','Pregnancy','Office on Women''s Health','https://www.womenshealth.gov/pregnancy','public_health_body','{US}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000006','Breastfeeding resources','La Leche League International','https://llli.org','professional_org','{US}',2,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000007','Pregnancy & baby health','March of Dimes','https://www.marchofdimes.org','professional_org','{US}',2,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000008','Medications & pregnancy','MotherToBaby (OTIS)','https://mothertobaby.org','professional_org','{US}',2,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000009','Pregnancy health','American Pregnancy Association','https://americanpregnancy.org','news','{US}',3,true,'Trusted registry (consumer info).'),
-- Europe / UK
('f1000000-0000-0000-0000-00000000000a','Antenatal & postnatal guidance','NICE','https://www.nice.org.uk','clinical_guideline','{EU}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-00000000000b','Patient information','RCOG (Royal College of Obstetricians)','https://www.rcog.org.uk','professional_org','{EU}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-00000000000c','Midwifery guidance','Royal College of Midwives','https://www.rcm.org.uk','professional_org','{EU}',2,true,'Trusted registry.'),
('f1000000-0000-0000-0000-00000000000d','Pregnancy information','Tommy''s','https://www.tommys.org','professional_org','{EU}',2,true,'Trusted registry.'),
('f1000000-0000-0000-0000-00000000000e','Food safety in pregnancy','EFSA (European Food Safety Authority)','https://www.efsa.europa.eu','public_health_body','{EU}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-00000000000f','Medicines in pregnancy','European Medicines Agency','https://www.ema.europa.eu','public_health_body','{EU}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000010','Start for Life','NHS Start for Life','https://www.nhs.uk/start-for-life','public_health_body','{EU}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000011','Pregnancy & baby','HSE (Ireland)','https://www2.hse.ie','public_health_body','{EU}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000012','Schwangerschaft & Gesundheit','Robert Koch Institute','https://www.rki.de','public_health_body','{EU}',1,true,'Trusted registry (Germany).'),
('f1000000-0000-0000-0000-000000000013','Grossesse & santé','Haute Autorité de Santé','https://www.has-sante.fr','clinical_guideline','{EU}',1,true,'Trusted registry (France).'),
('f1000000-0000-0000-0000-000000000014','Food risks in pregnancy','BfR (Federal Institute for Risk Assessment)','https://www.bfr.bund.de','public_health_body','{EU}',1,true,'Trusted registry (Germany).'),
('f1000000-0000-0000-0000-000000000015','Maternal health evidence','Cochrane','https://www.cochrane.org','peer_reviewed','{EU,US}',1,true,'Trusted registry (systematic reviews).'),
-- Australia
('f1000000-0000-0000-0000-000000000016','Pregnancy care guidelines','Australian Department of Health','https://www.health.gov.au','public_health_body','{AU}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000017','Clinical guidelines','NHMRC','https://www.nhmrc.gov.au','clinical_guideline','{AU}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000018','Pregnancy & newborns','Raising Children Network','https://raisingchildren.net.au','public_health_body','{AU}',2,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000019','Breastfeeding information','Australian Breastfeeding Association','https://www.breastfeeding.asn.au','professional_org','{AU}',2,true,'Trusted registry.'),
('f1000000-0000-0000-0000-00000000001a','Pregnancy','Better Health Channel','https://www.betterhealth.vic.gov.au','public_health_body','{AU}',2,true,'Trusted registry (Victoria).'),
('f1000000-0000-0000-0000-00000000001b','Food safety in pregnancy','Food Standards Australia New Zealand','https://www.foodstandards.gov.au','public_health_body','{AU}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-00000000001c','Pregnancy & birth','The Royal Women''s Hospital','https://www.thewomens.org.au','professional_org','{AU}',2,true,'Trusted registry.'),
('f1000000-0000-0000-0000-00000000001d','Early parenting','Karitane','https://karitane.com.au','professional_org','{AU}',2,true,'Trusted registry.'),
-- China
('f1000000-0000-0000-0000-00000000001e','妇幼健康 (Maternal & child health)','Chinese Center for Disease Control','https://www.chinacdc.cn','public_health_body','{CN}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-00000000001f','临床指南 (Clinical guidance)','Chinese Medical Association','https://www.cma.org.cn','professional_org','{CN}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000020','围产医学 (Perinatal medicine)','Chinese Society of Perinatal Medicine','https://www.cma.org.cn/col/col34/index.html','professional_org','{CN}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000021','妇产科 (Obstetrics)','Peking Union Medical College Hospital','https://www.pumch.cn','professional_org','{CN}',2,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000022','孕产知识 (Pregnancy knowledge)','DXY (丁香园)','https://dxy.com','news','{CN}',3,true,'Trusted registry (medical info platform).'),
-- International
('f1000000-0000-0000-0000-000000000023','Maternal & newborn health','UNICEF','https://www.unicef.org','public_health_body','{US,EU,CN,AU}',1,true,'Trusted registry.'),
('f1000000-0000-0000-0000-000000000024','Medicines in pregnancy (bumps)','UK Teratology Information Service','https://www.medicinesinpregnancy.org','professional_org','{EU}',2,true,'Trusted registry.')
on conflict (id) do nothing;

commit;
