-- =============================================================================
-- Seed 0021 — ingredients, concerns, mappings, and product/ingredient sources
-- =============================================================================
-- First-pass content for the product foundation. Safety ratings are conservative
-- and reuse the shared evidence scale. Idempotent (on conflict do nothing).
-- Not medical advice; a starting point to be refined against live evidence.
-- =============================================================================

begin;

-- --- Ingredients ------------------------------------------------------------
insert into ingredients (slug, name, aliases, category, what_it_does, evidence_level, preg_safety, lactation_safety, dose_low, dose_high, dose_unit, food_sources, interactions, cost_tier, is_tcm, notes, sort) values
('folate','Folate','{folic acid,vitamin B9}','vitamin','Prevents neural-tube defects and supports healthy cell growth.','strong_evidence','safe','safe',400,600,'mcg','Leafy greens, legumes, fortified grains',null,1,false,'Recommended before and throughout pregnancy.',1),
('iron','Iron','{ferrous}','mineral','Carries oxygen and prevents the anaemia that drives fatigue.','strong_evidence','safe','safe',27,30,'mg','Red meat, lentils, spinach','Take apart from calcium; vitamin C aids absorption',1,false,'Needs rise in pregnancy and deficiency is common postpartum.',2),
('iodine','Iodine','{}','mineral','Supports thyroid function and baby brain development.','strong_evidence','safe','safe',150,220,'mcg','Dairy, seafood, iodised salt',null,1,false,null,3),
('dha','DHA (omega-3)','{docosahexaenoic acid,fish oil}','omega','Supports brain and eye development, and mood.','strong_evidence','safe','safe',200,300,'mg','Oily fish, algae oil',null,2,false,'Algae oil is a vegan source.',4),
('choline','Choline','{}','nutrient','Supports baby brain and nervous-system development.','strong_evidence','safe','safe',450,550,'mg','Eggs, meat, soy',null,2,false,'Often under-supplied by standard prenatals.',5),
('calcium','Calcium','{}','mineral','Builds bone and protects the mother''s own stores.','strong_evidence','safe','safe',1000,1000,'mg','Dairy, tofu, fortified plant milk','Take apart from iron',1,false,null,6),
('vitamin-d','Vitamin D','{cholecalciferol,D3}','vitamin','Supports bone, immune function and mood.','strong_evidence','safe','safe',600,2000,'IU','Sunlight, oily fish, fortified foods',null,1,false,'Deficiency is widespread.',7),
('vitamin-b12','Vitamin B12','{cobalamin}','vitamin','Supports energy, nerves and red-blood-cell formation.','strong_evidence','safe','safe',2,3,'mcg','Animal foods; fortified foods for vegans',null,1,false,null,8),
('magnesium','Magnesium','{}','mineral','Supports muscle relaxation, sleep, mood and eases cramps.','strong_evidence','safe','safe',300,360,'mg','Nuts, seeds, greens, dark chocolate',null,1,false,'The glycinate form is gentle and calming.',9),
('zinc','Zinc','{}','mineral','Supports immune function, skin repair and hair.','strong_evidence','safe','safe',11,12,'mg','Meat, shellfish, seeds','Competes with copper at high doses',1,false,null,10),
('vitamin-c','Vitamin C','{ascorbic acid}','vitamin','Supports collagen formation, immunity and iron absorption.','strong_evidence','safe','safe',85,120,'mg','Citrus, peppers, berries','Boosts iron absorption',1,false,null,11),
('probiotics','Probiotics','{lactobacillus,bifidobacterium}','probiotic','Supports gut balance and digestion.','strong_evidence','safe','safe',null,null,null,'Yoghurt, kefir, fermented foods',null,2,false,'Benefit is strain-specific.',12),
('collagen','Collagen peptides','{hydrolysed collagen}','protein','Supports skin elasticity, hair and connective tissue.','traditional_practice','insufficient','safe',2500,10000,'mg','Bone broth',null,2,false,'Limited pregnancy data; widely used postpartum.',13),
('biotin','Biotin','{vitamin B7}','vitamin','Supports hair and nail strength, clearest where deficient.','strong_evidence','safe','safe',30,30,'mcg','Eggs, nuts, seeds','Can skew some lab tests',1,false,null,14),
('protein-whey','Protein (whey)','{whey protein}','protein','Supports recovery, satiety, blood sugar and milk production.','strong_evidence','safe','safe',20,30,'g','Dairy; plant blends as an alternative',null,1,false,null,15),
('fiber','Fibre','{psyllium,inulin}','nutrient','Relieves constipation, feeds gut bacteria and steadies blood sugar.','strong_evidence','safe','safe',25,30,'g','Whole grains, vegetables, legumes','Take with plenty of water',1,false,null,16),
('ginger','Ginger','{zingiber}','botanical','Eases nausea and morning sickness.','strong_evidence','caution','safe',250,1000,'mg','Fresh root, tea','High doses may thin blood',1,true,'Culinary amounts are well tolerated.',17),
('vitamin-b6','Vitamin B6','{pyridoxine}','vitamin','Reduces nausea and supports mood.','strong_evidence','safe','safe',10,25,'mg','Poultry, banana, potato',null,1,false,'A first-line option for pregnancy nausea.',18),
('ashwagandha','Ashwagandha','{withania somnifera}','botanical','Traditionally used for stress and sleep.','anecdotal','avoid','insufficient',null,null,null,null,null,2,true,'Not recommended in pregnancy; caution while nursing.',19),
('omega3-epa','EPA (omega-3)','{eicosapentaenoic acid}','omega','Supports mood and a healthy inflammatory response.','strong_evidence','safe','safe',250,500,'mg','Oily fish',null,2,false,null,20),
('vitamin-a','Vitamin A','{retinol,beta-carotene}','vitamin','Supports vision, skin and immune function.','strong_evidence','caution','caution',700,770,'mcg','Sweet potato and carrots (beta-carotene)','High-dose retinol and liver are best avoided in pregnancy',1,false,'The beta-carotene form is the safe route.',21),
('caffeine','Caffeine','{}','stimulant','Provides short-term energy and alertness.','strong_evidence','caution','caution',null,200,'mg','Coffee, tea','Keep under 200 mg per day in pregnancy',1,false,null,22),
('melatonin','Melatonin','{}','hormone','Supports falling asleep.','traditional_practice','insufficient','insufficient',500,3000,'mcg',null,null,1,false,'Limited pregnancy and lactation data.',23),
('l-theanine','L-theanine','{}','amino acid','Supports calm focus without sedation.','anecdotal','insufficient','insufficient',100,200,'mg','Green tea',null,1,false,null,24),
('fenugreek','Fenugreek','{trigonella}','botanical','Traditional galactagogue used for milk supply.','anecdotal','avoid','caution',null,null,null,'Seeds, tea','May lower blood sugar',1,false,'Avoid in pregnancy; monitor while nursing.',25),
('moringa','Moringa','{malunggay}','botanical','Nutrient-dense leaf, traditionally used to support milk supply.','traditional_practice','insufficient','caution',null,null,null,'Leaves, powder',null,2,false,'Popular across South-East Asian markets.',26),
('hyaluronic-acid','Hyaluronic acid','{}','compound','Supports skin hydration and plumpness.','anecdotal','insufficient','insufficient',120,120,'mg',null,null,2,false,null,27),
('silica','Silica','{silicon}','mineral','Supports hair, skin and nail structure.','anecdotal','insufficient','insufficient',null,null,null,'Oats, bananas',null,2,false,null,28),
('selenium','Selenium','{}','mineral','Supports thyroid and immune function as an antioxidant.','strong_evidence','safe','safe',60,70,'mcg','Brazil nuts, fish',null,1,false,null,29),
('vitamin-k2','Vitamin K2','{menaquinone}','vitamin','Helps direct calcium into bone.','traditional_practice','safe','safe',90,120,'mcg','Natto, hard cheese, egg yolk',null,2,false,null,30),
('copper','Copper','{}','mineral','Works alongside iron and supports connective tissue.','strong_evidence','safe','safe',1,1,'mg','Shellfish, nuts, seeds','Balanced against zinc',1,false,null,31),
('inositol','Inositol','{myo-inositol}','compound','Supports mood, blood sugar and hormonal balance.','traditional_practice','insufficient','insufficient',2000,4000,'mg','Fruit, beans',null,2,false,null,32),
('rhodiola','Rhodiola','{rhodiola rosea}','botanical','Traditionally used for fatigue and stress.','anecdotal','avoid','insufficient',null,null,null,null,null,2,true,null,33),
('peppermint','Peppermint','{mentha}','botanical','Eases bloating and supports digestion.','traditional_practice','caution','caution',null,null,null,'Tea, oil','Large amounts may reduce milk supply',1,false,null,34),
('chamomile','Chamomile','{matricaria}','botanical','Calming, and supports sleep.','traditional_practice','caution','caution',null,null,null,'Tea',null,1,false,null,35),
('saffron','Saffron','{crocus sativus}','botanical','Emerging evidence for supporting low mood.','traditional_practice','avoid','insufficient',15,30,'mg',null,null,3,true,'Avoid higher doses in pregnancy.',36),
('maca','Maca','{lepidium meyenii}','botanical','Traditionally used for energy and libido.','anecdotal','insufficient','insufficient',1500,3000,'mg','Powder',null,2,false,null,37),
('evening-primrose-oil','Evening primrose oil','{EPO}','botanical','Traditional hormonal and skin support.','anecdotal','caution','insufficient',null,null,null,null,null,2,false,null,38),
('vitamin-e','Vitamin E','{tocopherol}','vitamin','An antioxidant that supports skin.','traditional_practice','safe','safe',15,15,'mg','Nuts, seeds, oils',null,1,false,'Dietary amounts; avoid mega-doses.',39),
('curcumin','Curcumin','{turmeric extract}','botanical','Supports a healthy inflammatory response.','traditional_practice','caution','insufficient',null,null,null,'Turmeric','Culinary amounts are fine; concentrated extracts warrant caution',2,true,null,40)
on conflict (slug) do nothing;

-- --- Concerns ---------------------------------------------------------------
insert into concerns (slug, name, category, blurb, stages, desire, willingness, repeatability, whitespace, provability, sort) values
('hair-loss','Hair loss & hair quality','beauty','Postpartum shedding peaks around three to four months and is one of the most distressing visible changes.','{postpartum_months_1_3,postpartum_months_4_12}',5,5,4,4,3,1),
('weight-body','Weight retention & body composition','body','Returning to a comfortable body, safely, without crash dieting while nursing.','{postpartum_months_1_3,postpartum_months_4_12}',5,5,4,3,3,2),
('energy','Energy & fatigue','energy','Deep daily exhaustion. The most universal postpartum experience.','{pregnancy_t3,postpartum_early,postpartum_months_1_3,postpartum_months_4_12}',5,4,5,3,4,3),
('stretch-marks','Stretch marks & skin elasticity','beauty','Skin recovery and elasticity through pregnancy and after.','{pregnancy_t2,pregnancy_t3,postpartum_early}',4,5,4,3,3,4),
('sleep','Sleep quality','mind','Broken, shallow sleep, and how to rest better in the windows she gets.','{postpartum_early,postpartum_months_1_3,postpartum_months_4_12}',5,4,4,3,3,5),
('mood','Mood, stress & emotional wellbeing','mind','Emotional support that stays the right side of the medical line.','{postpartum_early,postpartum_months_1_3,postpartum_months_4_12}',5,4,4,3,3,6),
('libido','Libido & sexual wellbeing','intimate','Reconnecting with desire and comfort. Under-served and often taboo.','{postpartum_months_4_12}',4,4,3,4,3,7),
('digestion','Digestion, bloating & constipation','recovery','Common, uncomfortable and very treatable.','{pregnancy_t3,postpartum_early,postpartum_months_1_3}',4,3,4,3,4,8),
('milk-supply','Milk supply & breastfeeding','feeding','Intense support during the breastfeeding window.','{postpartum_early,postpartum_months_1_3,postpartum_months_4_12}',5,3,3,3,3,9),
('hormonal','Hormonal changes','body','The shifts underneath many of the other symptoms.','{postpartum_early,postpartum_months_1_3,postpartum_months_4_12}',4,3,4,3,3,10),
('depletion','Nutritional depletion','recovery','Replenishing what pregnancy and feeding draw down.','{postpartum_early,postpartum_months_1_3,postpartum_months_4_12}',3,3,4,3,4,11),
('complexion','Complexion, pigmentation & dullness','beauty','Brightness and evenness as skin recovers.','{postpartum_months_1_3,postpartum_months_4_12}',3,4,4,3,3,12),
('joint-bone','Joint, muscle & bone health','recovery','Rebuilding strength and protecting bone.','{postpartum_months_4_12}',3,3,3,3,4,13),
('cellulite','Cellulite & skin texture','beauty','Notoriously hard to shift, and hard to prove.','{postpartum_months_4_12}',3,4,3,4,2,14),
('pelvic-floor','Pelvic floor & core recovery','recovery','Important recovery, usually led by physiotherapy.','{postpartum_early,postpartum_months_1_3}',4,3,2,3,3,15),
('body-changes','Breast & body changes','body','Adjusting to lasting changes in breasts and body.','{postpartum_months_4_12}',3,2,2,3,3,16)
on conflict (slug) do nothing;

-- --- Concern -> ingredient mappings -----------------------------------------
insert into concern_ingredients (concern_id, ingredient_id, strength)
select c.id, i.id, v.strength
from (values
  ('hair-loss','iron',3),('hair-loss','biotin',2),('hair-loss','zinc',2),('hair-loss','collagen',2),('hair-loss','vitamin-d',2),('hair-loss','silica',2),('hair-loss','protein-whey',2),('hair-loss','selenium',1),
  ('weight-body','protein-whey',3),('weight-body','fiber',2),('weight-body','inositol',2),('weight-body','l-theanine',1),('weight-body','caffeine',1),
  ('energy','iron',3),('energy','vitamin-b12',3),('energy','vitamin-b6',2),('energy','magnesium',2),('energy','vitamin-d',2),('energy','caffeine',1),
  ('stretch-marks','collagen',3),('stretch-marks','vitamin-c',2),('stretch-marks','zinc',2),('stretch-marks','hyaluronic-acid',2),('stretch-marks','vitamin-e',2),('stretch-marks','silica',1),
  ('sleep','magnesium',3),('sleep','melatonin',2),('sleep','l-theanine',2),('sleep','chamomile',2),
  ('mood','omega3-epa',3),('mood','vitamin-d',2),('mood','magnesium',2),('mood','vitamin-b6',2),('mood','saffron',2),('mood','l-theanine',2),
  ('libido','maca',3),('libido','zinc',2),('libido','magnesium',1),('libido','vitamin-d',1),
  ('digestion','fiber',3),('digestion','probiotics',3),('digestion','magnesium',2),('digestion','peppermint',2),('digestion','ginger',1),
  ('milk-supply','fenugreek',3),('milk-supply','moringa',2),('milk-supply','protein-whey',2),('milk-supply','fiber',1),
  ('hormonal','magnesium',2),('hormonal','vitamin-d',2),('hormonal','omega3-epa',2),('hormonal','inositol',2),('hormonal','evening-primrose-oil',2),('hormonal','vitamin-b6',2),
  ('depletion','iron',3),('depletion','folate',2),('depletion','vitamin-b12',2),('depletion','dha',2),('depletion','calcium',2),('depletion','iodine',2),('depletion','choline',2),
  ('complexion','vitamin-c',3),('complexion','collagen',2),('complexion','zinc',2),('complexion','vitamin-a',2),('complexion','probiotics',1),
  ('joint-bone','calcium',3),('joint-bone','vitamin-d',3),('joint-bone','vitamin-k2',2),('joint-bone','magnesium',2),('joint-bone','collagen',2),('joint-bone','omega3-epa',1),
  ('cellulite','collagen',2),('cellulite','caffeine',1),
  ('pelvic-floor','collagen',1),('pelvic-floor','vitamin-c',1),('pelvic-floor','protein-whey',1),
  ('body-changes','collagen',2),('body-changes','protein-whey',2),('body-changes','vitamin-c',1)
) as v(concern_slug, ing_slug, strength)
join concerns c on c.slug = v.concern_slug
join ingredients i on i.slug = v.ing_slug
on conflict (concern_id, ingredient_id) do nothing;

-- --- Notable per-market regulatory notes ------------------------------------
insert into ingredient_markets (ingredient_id, market, status, claim_rules)
select i.id, v.market::market, v.status, v.rules
from (values
  ('vitamin-a','US','restricted','High-dose retinol restricted in pregnancy; beta-carotene preferred.'),
  ('vitamin-a','EU','restricted','Retinol upper limits apply; beta-carotene preferred.'),
  ('ashwagandha','US','restricted','Not advised in pregnancy.'),
  ('ashwagandha','EU','restricted','Not advised in pregnancy.'),
  ('ashwagandha','AU','restricted','Not advised in pregnancy.'),
  ('fenugreek','EU','caution','Galactagogue use is not formally approved.'),
  ('caffeine','EU','allowed','Guidance of 200 mg per day or less in pregnancy.'),
  ('saffron','US','caution','Higher doses discouraged in pregnancy.')
) as v(ing_slug, market, status, rules)
join ingredients i on i.slug = v.ing_slug
on conflict (ingredient_id, market) do nothing;

-- --- Product & ingredient evidence sources (extends the registry) -----------
insert into sources (id, title, publisher, url, source_type, markets, credibility_tier, enabled, notes) values
('b1000000-0000-0000-0000-000000000001','Supplement & ingredient evidence','Examine','https://examine.com','peer_reviewed','{US,EU,AU,CN}',1,true,'Independent synthesis of supplement research.'),
('b1000000-0000-0000-0000-000000000002','Dietary supplement fact sheets','NIH Office of Dietary Supplements','https://ods.od.nih.gov','public_health_body','{US}',1,true,'US government supplement reference.'),
('b1000000-0000-0000-0000-000000000003','Drugs & supplements in lactation (LactMed)','NIH / National Library of Medicine','https://www.ncbi.nlm.nih.gov/books/NBK501922/','public_health_body','{US}',1,true,'Breastfeeding safety database.'),
('b1000000-0000-0000-0000-000000000004','Exposures in pregnancy & lactation','MotherToBaby (OTIS)','https://mothertobaby.org','professional_org','{US}',1,true,'Pregnancy and lactation exposure guidance.'),
('b1000000-0000-0000-0000-000000000005','Nutrient values & health claims','European Food Safety Authority','https://www.efsa.europa.eu','public_health_body','{EU}',1,true,'EU nutrient and health-claim authority.'),
('b1000000-0000-0000-0000-000000000006','Dietary supplements regulation','U.S. Food & Drug Administration','https://www.fda.gov','public_health_body','{US}',1,true,'US supplement regulation.'),
('b1000000-0000-0000-0000-000000000007','Complementary medicines','Therapeutic Goods Administration','https://www.tga.gov.au','public_health_body','{AU}',1,true,'Australian supplement regulation.')
on conflict (id) do nothing;

commit;
