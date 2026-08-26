-- =============================================================================
-- Seed 0022 — commercial engine: spend map, competitors, complaints, moments
-- =============================================================================
-- First-pass market data we seed ourselves (no external list needed). Values
-- are illustrative and refined against live research. Idempotent.
-- =============================================================================

begin;

-- --- Spend categories -------------------------------------------------------
insert into spend_categories (slug, name, recurrence, sort) values
('supplements','Supplements & vitamins','recurring',1),
('protein-collagen','Protein / collagen / broths / powders','recurring',2),
('functional-snacks','Functional snacks & drinks','recurring',3),
('haircare','Haircare / hair-loss','recurring',4),
('skincare','Skincare & body care','recurring',5),
('sleep-stress','Sleep & stress products','recurring',6),
('lactation','Lactation products','recurring',7),
('devices-apps','Devices / apps / subscriptions','recurring',8),
('intimate','Intimate & sexual wellness','mixed',9),
('meal-support','Meal support / nutrition','mixed',10),
('fitness','Fitness / physical recovery','mixed',11),
('low-tox','Low-tox personal & home care','mixed',12),
('garments','Clothing / compression / recovery garments','oneoff',13),
('pelvic-floor','Pelvic-floor products','oneoff',14),
('beauty-treatments','Beauty treatments','oneoff',15)
on conflict (slug) do nothing;

-- --- Stage x category spend map (0..5 relative spend) -----------------------
insert into spend_map (stage, category_slug, spend_index)
select v.stage, v.cat, v.idx from (values
  ('t1','supplements',4),('t2','supplements',4),('t3','supplements',4),('pp_0_6w','supplements',3),('pp_6w_3m','supplements',4),('pp_3_6m','supplements',4),('pp_6_12m','supplements',4),('pp_12_24m','supplements',3),
  ('t2','protein-collagen',2),('t3','protein-collagen',2),('pp_0_6w','protein-collagen',3),('pp_6w_3m','protein-collagen',4),('pp_3_6m','protein-collagen',4),('pp_6_12m','protein-collagen',3),('pp_12_24m','protein-collagen',2),
  ('t1','functional-snacks',2),('t2','functional-snacks',3),('t3','functional-snacks',3),('pp_0_6w','functional-snacks',2),('pp_6w_3m','functional-snacks',3),('pp_3_6m','functional-snacks',3),('pp_6_12m','functional-snacks',3),('pp_12_24m','functional-snacks',3),
  ('pp_6w_3m','haircare',2),('pp_3_6m','haircare',5),('pp_6_12m','haircare',4),('pp_12_24m','haircare',2),
  ('t2','skincare',3),('t3','skincare',4),('pp_0_6w','skincare',3),('pp_6w_3m','skincare',3),('pp_3_6m','skincare',3),('pp_6_12m','skincare',2),
  ('pp_0_6w','sleep-stress',4),('pp_6w_3m','sleep-stress',4),('pp_3_6m','sleep-stress',3),('pp_6_12m','sleep-stress',3),('pp_12_24m','sleep-stress',2),
  ('pp_0_6w','lactation',5),('pp_6w_3m','lactation',4),('pp_3_6m','lactation',2),
  ('t1','devices-apps',2),('t2','devices-apps',2),('t3','devices-apps',3),('pp_0_6w','devices-apps',3),('pp_6w_3m','devices-apps',2),('pp_3_6m','devices-apps',2),('pp_6_12m','devices-apps',2),('pp_12_24m','devices-apps',2),
  ('pp_3_6m','intimate',2),('pp_6_12m','intimate',3),('pp_12_24m','intimate',2),
  ('pp_0_6w','meal-support',4),('pp_6w_3m','meal-support',3),
  ('pp_6w_3m','fitness',2),('pp_3_6m','fitness',3),('pp_6_12m','fitness',3),('pp_12_24m','fitness',3),
  ('t2','low-tox',2),('t3','low-tox',2),('pp_0_6w','low-tox',2),('pp_6w_3m','low-tox',2),('pp_3_6m','low-tox',2),('pp_6_12m','low-tox',2),
  ('t3','garments',3),('pp_0_6w','garments',5),('pp_6w_3m','garments',2),
  ('pp_0_6w','pelvic-floor',2),('pp_6w_3m','pelvic-floor',3),
  ('pp_6_12m','beauty-treatments',2),('pp_12_24m','beauty-treatments',3)
) as v(stage, cat, idx)
join spend_categories sc on sc.slug = v.cat
on conflict (stage, category_slug) do nothing;

-- --- Competitors (30 real brands, mapped on the grid dimensions) -------------
insert into competitors (id, company, markets, categories, positioning, format, price_tier, subscription, review_score, repeatability, hero_sku, hero_benefit, url) values
('e2000000-0000-0000-0000-000000000001','Perelel','{US}','{prenatal,postpartum,vitamins}','OB-GYN-founded stage-based packs','capsules',3,true,4.7,'high','Stage-based prenatal packs','Vitamins matched to each stage','https://perelelhealth.com'),
('e2000000-0000-0000-0000-000000000002','Needed','{US}','{prenatal,nutrition}','Radically better prenatal nutrition','capsules+powder',3,true,4.8,'high','Prenatal Multi','Practitioner-grade prenatal','https://thisisneeded.com'),
('e2000000-0000-0000-0000-000000000003','Ritual','{US}','{vitamins,prenatal}','Traceable, transparent ingredients','capsules',2,true,4.4,'high','Essential Prenatal','Traceable ingredients','https://ritual.com'),
('e2000000-0000-0000-0000-000000000004','FullWell','{US}','{prenatal,fertility}','Dietitian-formulated, comprehensive','capsules',3,false,4.7,'medium','Prenatal Multivitamin','Comprehensive prenatal','https://fullwellfertility.com'),
('e2000000-0000-0000-0000-000000000005','Bumpin Blends','{US}','{functional-snacks,nutrition}','Symptom-targeted smoothie bites','smoothie bites',3,true,4.6,'high','Custom smoothies','Blends for each symptom','https://bumpinblends.com'),
('e2000000-0000-0000-0000-000000000006','Majka','{US}','{lactation,postpartum,protein}','Postpartum nutrition and lactation','powder',2,true,4.5,'high','Nourishing Lactation Protein','Postpartum nourishment','https://mymajka.com'),
('e2000000-0000-0000-0000-000000000007','Frida Mom','{US}','{postpartum,recovery,devices}','Unfiltered postpartum care essentials','topical+devices',1,false,4.6,'low','Postpartum Recovery Kit','Real postpartum care','https://frida.com'),
('e2000000-0000-0000-0000-000000000008','Bodily','{US}','{postpartum,education,recovery}','Evidence-based postpartum kits','kits',2,false,4.5,'low','C-Section Ready Bundle','Recovery, evidence-led','https://bodily.com'),
('e2000000-0000-0000-0000-000000000009','Legendairy Milk','{US}','{lactation}','Herbal lactation support','capsules',1,false,4.4,'medium','Liquid Gold','Lactation herbs','https://legendairymilk.com'),
('e2000000-0000-0000-0000-00000000000a','Pink Stork','{US}','{pregnancy,wellness,tea}','Total women''s wellness range','tea+capsule+gummy',1,true,4.3,'high','Morning Sickness Tea','Broad wellness range','https://pinkstork.com'),
('e2000000-0000-0000-0000-00000000000b','Elix','{US}','{hormonal,cycle}','Herbal, TCM-informed hormonal support','liquid tincture',3,true,4.4,'high','Cycle Balance','Herbal hormone support','https://elixhealing.com'),
('e2000000-0000-0000-0000-00000000000c','HUM Nutrition','{US}','{beauty,hair,skin}','Beauty from within','capsules+gummy',2,true,4.4,'high','Hair Sweet Hair','Beauty supplements','https://humnutrition.com'),
('e2000000-0000-0000-0000-00000000000d','Nutrafol','{US}','{hair}','Clinically studied hair growth','capsules',3,true,4.5,'high','Postpartum','Postpartum hair growth','https://nutrafol.com'),
('e2000000-0000-0000-0000-00000000000e','Cymbiotika','{US}','{supplements,premium}','Luxury, bioavailable formulas','liposomal pouch',3,true,4.5,'high','Liposomal Vitamin C','Premium bioavailability','https://cymbiotika.com'),
('e2000000-0000-0000-0000-00000000000f','Moon Juice','{US}','{beauty,adaptogen}','Adaptogenic beauty and wellness','powder',3,false,4.3,'medium','SuperHair','Adaptogenic hair','https://moonjuice.com'),
('e2000000-0000-0000-0000-000000000010','Ora Organic','{US}','{vegan,supplements}','Organic, vegan formulas','powder+capsule',2,true,4.4,'high','Prenatal','Organic vegan prenatal','https://ora.organic'),
('e2000000-0000-0000-0000-000000000011','Seed','{US}','{probiotics,gut}','Clinically studied synbiotic','capsules',3,true,4.3,'high','DS-01','Gut and digestion','https://seed.com'),
('e2000000-0000-0000-0000-000000000012','MaryRuth Organics','{US}','{liquid,vitamins}','Liquid, easy-to-take vitamins','liquid+gummy',1,true,4.5,'high','Prenatal Liquid','Liquid prenatal','https://maryruthorganics.com'),
('e2000000-0000-0000-0000-000000000013','Blume','{US}','{beauty,gut}','Gut and skin from within','powder',2,false,4.3,'medium','SuperBelly','Gut and skin','https://blume.com'),
('e2000000-0000-0000-0000-000000000014','Wile','{US}','{hormonal,perimenopause}','Plant-based hormonal support','tincture+gummy',2,true,4.2,'medium','Hot Flash','Perimenopause support','https://wilewomen.com'),
('e2000000-0000-0000-0000-000000000015','The Better Menopause','{EU}','{menopause,supplements}','Menopause support supplements','capsules',2,true,4.4,'high','Menopause Multi','Menopause support','https://thebettermenopause.com'),
('e2000000-0000-0000-0000-000000000016','Gaia Herbs','{US}','{herbal,lactation}','Herbal heritage brand','capsules+liquid',2,false,4.4,'medium','Lactate Support','Herbal lactation','https://gaiaherbs.com'),
('e2000000-0000-0000-0000-000000000017','WeNatal','{US}','{prenatal,fertility}','Prenatal for both parents','capsules',3,true,4.7,'high','For Him & Her','Couples prenatal','https://wenatal.com'),
('e2000000-0000-0000-0000-000000000018','Hilma','{US}','{natural,wellness}','Science-backed natural remedies','capsules',2,false,4.3,'medium','Nausea Relief','Natural symptom relief','https://hilma.co'),
('e2000000-0000-0000-0000-000000000019','The Beauty Chef','{AU}','{beauty,gut}','Beauty through gut health','powder',3,true,4.5,'high','Glow Inner Beauty','Beauty through gut','https://thebeautychef.com'),
('e2000000-0000-0000-0000-00000000001a','Vida Glow','{AU}','{beauty,collagen}','Marine collagen ritual','powder sachet',3,true,4.5,'high','Natural Marine Collagen','Daily collagen sachet','https://vidaglow.com'),
('e2000000-0000-0000-0000-00000000001b','JSHealth','{AU}','{vitamins,hair}','Practitioner-formulated vitamins','capsules',2,true,4.6,'high','Hair + Energy','Hair and energy','https://jshealthvitamins.com'),
('e2000000-0000-0000-0000-00000000001c','Kin Fertility','{AU}','{fertility,prenatal,postpartum}','End-to-end reproductive care','capsules',2,true,4.4,'high','The Prenatal','Reproductive care','https://kinfertility.com.au'),
('e2000000-0000-0000-0000-00000000001d','Mumberry','{AU}','{pregnancy,protein}','Pregnancy-safe protein and nutrition','powder',2,false,4.3,'medium','Pregnancy Protein','Pregnancy-safe protein','https://mumberry.com.au'),
('e2000000-0000-0000-0000-00000000001e','Amrita Nutrition','{EU}','{prenatal,supplements}','European prenatal nutrition','capsules',2,false,4.2,'medium','Prenatal Complex','European prenatal','https://amrita-nutrition.com')
on conflict (id) do nothing;

-- --- Dissatisfaction: complaints, each becomes a design principle ------------
insert into complaints (gripe, concern_slug, design_principle, frequency, sort) values
('I don''t know what I actually need.',null,'A guided system, not a shelf of separate products.','dominant',1),
('Too many pills to take.',null,'Fewer, better products in formats she enjoys.','dominant',2),
('Is it even safe while breastfeeding?',null,'Safety-first labelling as the default, on every product.','dominant',3),
('It''s all about the baby, not me.',null,'Design unapologetically for the mother.','common',4),
('Support just stops at six weeks.',null,'Accompany her to 24 months and beyond.','common',5),
('Conflicting information; I don''t know who to trust.',null,'Show the evidence openly behind every claim.','common',6),
('It tastes bad and I dread taking it.','depletion','Make the sensory experience a core feature.','common',7),
('It feels either too clinical or too "wellness".',null,'Sit in the credible, beautiful middle.','common',8),
('The packaging is ugly and doesn''t fit my life.',null,'Design and portability as standard, not polish.','emerging',9),
('It''s too expensive for what it is.',null,'Justify the premium with proof and a real experience.','common',10)
on conflict (gripe) do nothing;

-- --- Trigger moments --------------------------------------------------------
insert into moments (slug, name, stage, concern_slug, channel, note, sort) values
('prep-birth','Preparing for birth','t3','depletion','Search, midwife','Nesting and stocking up. High intent.',1),
('exhaustion','Bone-tired exhaustion','pp_0_6w','energy','Search','Universal and early.',2),
('milk-drop','Milk supply drops','pp_0_6w','milk-supply','Forums, lactation consultant','Urgent and time-sensitive.',3),
('sleep-crash','Sleep falls apart','pp_0_6w','sleep','Search','Acute and recurring.',4),
('hair-falling','First clumps of hair fall','pp_3_6m','hair-loss','Social, search','A sharp emotional trigger around three to four months.',5),
('not-losing-weight','Not losing the weight','pp_3_6m','weight-body','Social','Comparison-driven and high spend.',6),
('back-to-work','Returning to work','pp_3_6m','energy','Email, social','Identity shift and routine reset.',7),
('weaning','Stopping breastfeeding','pp_6_12m','hormonal','Forums','A hormonal swing and new product needs.',8),
('libido-return','Libido not returning','pp_6_12m','libido','Private search','Under-served and discreet.',9),
('perimenopause','Entering perimenopause','pp_12_24m','hormonal','Search','The bridge to the next era.',10)
on conflict (slug) do nothing;

commit;
