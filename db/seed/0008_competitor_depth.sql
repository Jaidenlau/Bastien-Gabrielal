-- =============================================================================
-- 0008_competitor_depth.sql — Section D: competitor depth (ADDITIVE, idempotent)
-- =============================================================================
-- Adds price tiers and a claim-by-claim evidence check (their marketing claim →
-- our verdict: supported / partial / unsupported / positioning). Removes the two
-- placeholder "Example …" stubs and relinks their needs to real companies.
-- =============================================================================
begin;

alter table competitors add column if not exists price_tier text;  -- free | budget | mid | premium

create table if not exists competitor_claims (
  id            uuid primary key,
  competitor_id uuid not null references competitors(id) on delete cascade,
  claim         text not null,
  verdict       text not null,   -- supported | partial | unsupported | positioning
  assessment    text,
  created_at    timestamptz not null default now()
);

-- Price tiers.
update competitors set price_tier = case id
  when 'e1000000-0000-0000-0000-000000000001' then 'mid'      -- Frida
  when 'e1000000-0000-0000-0000-000000000002' then 'premium'  -- Willow
  when 'e1000000-0000-0000-0000-000000000003' then 'premium'  -- Elvie
  when 'e1000000-0000-0000-0000-000000000004' then 'mid'      -- Medela
  when 'e1000000-0000-0000-0000-000000000005' then 'budget'   -- Momcozy
  when 'e1000000-0000-0000-0000-000000000006' then 'budget'   -- Lansinoh
  when 'e1000000-0000-0000-0000-000000000007' then 'mid'      -- Bodily
  when 'e1000000-0000-0000-0000-000000000008' then 'premium'  -- Needed
  when 'e1000000-0000-0000-0000-000000000009' then 'premium'  -- Perelel
  when 'e1000000-0000-0000-0000-00000000000a' then 'mid'      -- Ritual
  when 'e1000000-0000-0000-0000-00000000000b' then 'mid'      -- Kindred Bravely
  when 'e1000000-0000-0000-0000-00000000000c' then 'free'     -- Peanut
  when 'e1000000-0000-0000-0000-00000000000d' then 'free'     -- Flo
  when 'e1000000-0000-0000-0000-00000000000e' then 'free'     -- Ovia
  when 'e1000000-0000-0000-0000-00000000000f' then 'free'     -- Babylist
  when 'e1000000-0000-0000-0000-000000000010' then 'premium'  -- Saint Bella
  when 'e1000000-0000-0000-0000-000000000011' then 'free'     -- Babytree
  when 'e1000000-0000-0000-0000-000000000012' then 'free'     -- Meiyou
  when 'e1000000-0000-0000-0000-000000000013' then 'mid'      -- Kin Fertility
  when 'e1000000-0000-0000-0000-000000000014' then 'mid'      -- My Expert Midwife
  else price_tier end
where id::text like 'e1000000-%';

-- Claim-by-claim evidence check (2 per company).
insert into competitor_claims (id, competitor_id, claim, verdict, assessment) values
('ec000000-0000-0000-0000-000000000001','e1000000-0000-0000-0000-000000000001','Products make postpartum recovery easier and less scary.','positioning','A product-usability/brand message, not a clinical outcome.'),
('ec000000-0000-0000-0000-000000000002','e1000000-0000-0000-0000-000000000001','The peri bottle improves comfort vs a standard squeeze bottle.','partial','Design plausibly helps comfort; no controlled clinical evidence.'),
('ec000000-0000-0000-0000-000000000003','e1000000-0000-0000-0000-000000000002','Pump anywhere, hands-free, with no tubes.','supported','A genuine, verifiable product feature.'),
('ec000000-0000-0000-0000-000000000004','e1000000-0000-0000-0000-000000000002','Expresses as much milk as a traditional pump.','partial','Output varies by user; independent reports are mixed.'),
('ec000000-0000-0000-0000-000000000005','e1000000-0000-0000-0000-000000000003','Silent, discreet wearable pumping.','supported','A real product feature.'),
('ec000000-0000-0000-0000-000000000006','e1000000-0000-0000-0000-000000000003','The Trainer improves pelvic-floor strength.','partial','Pelvic-floor training is evidence-based in general; device-specific efficacy is largely internal.'),
('ec000000-0000-0000-0000-000000000007','e1000000-0000-0000-0000-000000000004','Research-based breast pumps.','supported','Medela has genuine research heritage.'),
('ec000000-0000-0000-0000-000000000008','e1000000-0000-0000-0000-000000000004','Our pumps increase milk production.','partial','Some evidence for 2-phase expression; individual results vary.'),
('ec000000-0000-0000-0000-000000000009','e1000000-0000-0000-0000-000000000005','Comfortable, affordable wearable pumping for everyone.','positioning','Value/comfort framing, not a clinical claim.'),
('ec000000-0000-0000-0000-00000000000a','e1000000-0000-0000-0000-000000000005','Hospital-grade suction.','unsupported','A marketing term; build quality is reported as mixed.'),
('ec000000-0000-0000-0000-00000000000b','e1000000-0000-0000-0000-000000000006','Lanolin soothes and heals sore nipples.','partial','Widely used; evidence for faster healing vs alternatives is limited/mixed.'),
('ec000000-0000-0000-0000-00000000000c','e1000000-0000-0000-0000-000000000006','Breastfeeding made more comfortable.','positioning','Brand message.'),
('ec000000-0000-0000-0000-00000000000d','e1000000-0000-0000-0000-000000000007','Evidence-informed postpartum products.','partial','More sourcing-conscious than most peers; still product-level, not outcomes.'),
('ec000000-0000-0000-0000-00000000000e','e1000000-0000-0000-0000-000000000007','Prepares you for what postpartum is really like.','positioning','Editorial/education framing.'),
('ec000000-0000-0000-0000-00000000000f','e1000000-0000-0000-0000-000000000008','Optimally-dosed nutrition most prenatals under-deliver.','partial','Some nutrients exceed standard doses; "optimal" needs a per-nutrient evidence check.'),
('ec000000-0000-0000-0000-000000000010','e1000000-0000-0000-0000-000000000008','Practitioner-approved.','positioning','Endorsement framing, not efficacy.'),
('ec000000-0000-0000-0000-000000000011','e1000000-0000-0000-0000-000000000009','Stage-specific packs give targeted support each trimester.','positioning','Packaging concept; underlying nutrients are standard.'),
('ec000000-0000-0000-0000-000000000012','e1000000-0000-0000-0000-000000000009','Doctor-founded formulations.','supported','Provenance is real; efficacy remains guideline-level.'),
('ec000000-0000-0000-0000-000000000013','e1000000-0000-0000-0000-00000000000a','Traceable ingredients, no shady extras.','supported','Transparency is a genuine, verifiable differentiator.'),
('ec000000-0000-0000-0000-000000000014','e1000000-0000-0000-0000-00000000000a','Better absorption via delayed-release capsule.','partial','Bioavailability claims need independent evidence.'),
('ec000000-0000-0000-0000-000000000015','e1000000-0000-0000-0000-00000000000b','The most comfortable nursing/maternity basics.','positioning','Subjective product positioning.'),
('ec000000-0000-0000-0000-000000000016','e1000000-0000-0000-0000-00000000000b','Makes breastfeeding easier.','partial','Convenience benefit, not a medical outcome.'),
('ec000000-0000-0000-0000-000000000017','e1000000-0000-0000-0000-00000000000c','Support and connection through every stage.','positioning','A community platform message.'),
('ec000000-0000-0000-0000-000000000018','e1000000-0000-0000-0000-00000000000c','Trusted information.','unsupported','User-generated content is anecdotal by nature; not a verified source.'),
('ec000000-0000-0000-0000-000000000019','e1000000-0000-0000-0000-00000000000d','Personalised, medically-reviewed insights.','partial','Content is reviewed but general; not personalised medical advice.'),
('ec000000-0000-0000-0000-00000000001a','e1000000-0000-0000-0000-00000000000d','Accurately predicts your cycle and ovulation.','partial','Predictions are statistical estimates, not diagnostic.'),
('ec000000-0000-0000-0000-00000000001b','e1000000-0000-0000-0000-00000000000e','Clinically-guided pregnancy tracking and coaching.','partial','Backed by clinical partnerships; still tracking/education.'),
('ec000000-0000-0000-0000-00000000001c','e1000000-0000-0000-0000-00000000000e','Improves maternal health outcomes.','unsupported','An employer-facing claim with limited independent evidence.'),
('ec000000-0000-0000-0000-00000000001d','e1000000-0000-0000-0000-00000000000f','The best guidance on what to actually buy.','positioning','Commercially-influenced product guidance.'),
('ec000000-0000-0000-0000-00000000001e','e1000000-0000-0000-0000-00000000000f','Expert product recommendations.','partial','Editorial plus commercial incentives.'),
('ec000000-0000-0000-0000-00000000001f','e1000000-0000-0000-0000-000000000010','Superior recovery through premium confinement care.','unsupported','A recovery claim layered over a traditional-practice base; not clinically established.'),
('ec000000-0000-0000-0000-000000000020','e1000000-0000-0000-0000-000000000010','Luxury, hotel-grade postpartum care.','positioning','Service/brand positioning.'),
('ec000000-0000-0000-0000-000000000021','e1000000-0000-0000-0000-000000000011','Everything for pregnancy and early parenting in one place.','positioning','Platform breadth message.'),
('ec000000-0000-0000-0000-000000000022','e1000000-0000-0000-0000-000000000011','Trusted expert content.','partial','Community + commercial; content quality varies and is not evidence-rated.'),
('ec000000-0000-0000-0000-000000000023','e1000000-0000-0000-0000-000000000012','Your personal cycle and pregnancy companion.','positioning','Consumer-app framing.'),
('ec000000-0000-0000-0000-000000000024','e1000000-0000-0000-0000-000000000012','Accurate health insights.','partial','Tracking plus general educational content.'),
('ec000000-0000-0000-0000-000000000025','e1000000-0000-0000-0000-000000000013','End-to-end reproductive and postpartum care.','partial','Mixes telehealth with DTC products; verify medical vs commercial per line.'),
('ec000000-0000-0000-0000-000000000026','e1000000-0000-0000-0000-000000000013','Science-backed products.','partial','Some grounding; specific product claims need per-line evidence.'),
('ec000000-0000-0000-0000-000000000027','e1000000-0000-0000-0000-000000000014','Products created by midwives for real recovery needs.','supported','Clinician provenance is genuine.'),
('ec000000-0000-0000-0000-000000000028','e1000000-0000-0000-0000-000000000014','Clinically proven to aid recovery.','partial','Provenance is not proof; specific efficacy claims need evidence.')
on conflict (id) do nothing;

-- Retire the placeholder stubs; relink their needs to real companies.
insert into need_solutions (need_id, competitor_id) values
('d0000000-0000-0000-0000-000000000001','e1000000-0000-0000-0000-000000000010'),
('d0000000-0000-0000-0000-000000000002','e1000000-0000-0000-0000-000000000001'),
('d0000000-0000-0000-0000-000000000002','e1000000-0000-0000-0000-000000000007')
on conflict do nothing;
delete from need_solutions where competitor_id in
  ('e0000000-0000-0000-0000-000000000001','e0000000-0000-0000-0000-000000000002');
delete from competitors where id in
  ('e0000000-0000-0000-0000-000000000001','e0000000-0000-0000-0000-000000000002');

commit;
