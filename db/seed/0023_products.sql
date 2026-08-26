-- =============================================================================
-- Seed 0023 — the product catalogue (4 stage kits + 6 targeted products)
-- =============================================================================
-- Small by design (Bastien: few well-designed SKUs, not 200). Kits are the
-- System; products are add-ons the advisor suggests by concern. Idempotent.
-- =============================================================================

begin;

insert into products (slug, name, tagline, is_kit, format, price, subscription, stages, concerns, markets, hero, sort) values
-- --- The System: one kit per stage --------------------------------------------
('the-prenatal','The Prenatal','Everything the two of you need, matched to each trimester.',true,'Daily capsules + powder',68,true,'{preconception,pregnancy_t1,pregnancy_t2,pregnancy_t3}','{depletion,energy,mood}','{US,EU,AU}',true,1),
('the-fourth-trimester','The Fourth Trimester','Deep replenishment for the first six weeks.',true,'Nightly sachet + capsules',78,true,'{postpartum_early}','{depletion,energy,sleep,milk-supply}','{US,EU,AU}',true,2),
('the-recovery','The Recovery','Rebuild energy, mood and hair through months one to three.',true,'Daily powder + capsules',72,true,'{postpartum_months_1_3}','{hair-loss,energy,mood,depletion}','{US,EU,AU}',true,3),
('the-restore','The Restore','Body, hormones and hair as you find your feet again.',true,'Daily powder',68,true,'{postpartum_months_4_12}','{weight-body,hair-loss,hormonal,energy}','{US,EU,AU}',true,4),
-- --- Targeted add-ons ---------------------------------------------------------
('glow-ritual','Glow Ritual','A collagen-led ritual for skin and hair.',false,'Powder sachet',42,true,'{postpartum_early,postpartum_months_1_3,postpartum_months_4_12}','{stretch-marks,complexion,hair-loss}','{US,EU,AU}',false,5),
('nightcap','Nightcap','A calming evening blend for rest.',false,'Powder / tea',34,true,'{postpartum_early,postpartum_months_1_3,postpartum_months_4_12}','{sleep,mood}','{US,EU,AU}',false,6),
('vital-iron','Vital Iron+','Gentle iron with the cofactors that make it work.',false,'Daily capsule',28,true,'{pregnancy_t2,pregnancy_t3,postpartum_early,postpartum_months_1_3,postpartum_months_4_12}','{energy,depletion}','{US,EU,AU}',false,7),
('milkful','Milkful','A nursing blend for the breastfeeding window.',false,'Sachet',38,true,'{postpartum_early,postpartum_months_1_3}','{milk-supply}','{US,EU,AU}',false,8),
('roots','Roots','A focused complex for postpartum shedding.',false,'Daily capsule',36,true,'{postpartum_months_1_3,postpartum_months_4_12}','{hair-loss}','{US,EU,AU}',false,9),
('clarity-omega','Clarity Omega','Omega-3s for mood and clarity.',false,'Daily capsule',32,true,'{postpartum_early,postpartum_months_1_3,postpartum_months_4_12}','{mood,hormonal}','{US,EU,AU}',false,10)
on conflict (slug) do nothing;

-- --- Ingredients in each product ---------------------------------------------
insert into product_ingredients (product_id, ingredient_id, dose)
select p.id, i.id, v.dose from (values
  ('the-prenatal','folate',null),('the-prenatal','iron',null),('the-prenatal','iodine',null),('the-prenatal','dha',null),('the-prenatal','choline',null),('the-prenatal','vitamin-d',null),
  ('the-fourth-trimester','iron',null),('the-fourth-trimester','magnesium',null),('the-fourth-trimester','vitamin-d',null),('the-fourth-trimester','dha',null),('the-fourth-trimester','protein-whey',null),
  ('the-recovery','iron',null),('the-recovery','biotin',null),('the-recovery','protein-whey',null),('the-recovery','magnesium',null),('the-recovery','omega3-epa',null),
  ('the-restore','protein-whey',null),('the-restore','collagen',null),('the-restore','magnesium',null),('the-restore','vitamin-d',null),('the-restore','inositol',null),
  ('glow-ritual','collagen',null),('glow-ritual','vitamin-c',null),('glow-ritual','biotin',null),('glow-ritual','zinc',null),
  ('nightcap','magnesium',null),('nightcap','l-theanine',null),('nightcap','chamomile',null),
  ('vital-iron','iron',null),('vital-iron','vitamin-b12',null),('vital-iron','vitamin-c',null),
  ('milkful','fenugreek',null),('milkful','moringa',null),('milkful','protein-whey',null),
  ('roots','biotin',null),('roots','zinc',null),('roots','iron',null),('roots','collagen',null),('roots','silica',null),
  ('clarity-omega','omega3-epa',null),('clarity-omega','dha',null),('clarity-omega','vitamin-d',null)
) as v(pslug, islug, dose)
join products p on p.slug = v.pslug
join ingredients i on i.slug = v.islug
on conflict (product_id, ingredient_id) do nothing;

commit;
