-- =============================================================================
-- 0006_myths_and_datapoints.sql — Section B overdeliver (ADDITIVE, idempotent)
-- =============================================================================
-- Two new, source-backed content types:
--   • myths      — common belief vs. what the evidence says (cuts through the
--                  "wellness noise" the proposal calls out)
--   • data_points — the key quantified facts, surfaced as "by the numbers"
-- Self-contained: creates its tables if missing, then seeds. Safe to re-run.
-- =============================================================================
begin;

create table if not exists myths (
  id             uuid primary key,
  life_stage     life_stage,
  market         market,
  topic_domain   topic_domain,
  myth           text not null,
  reality        text not null,
  evidence_note  text,
  source_publisher text,
  source_url     text,
  created_at     timestamptz not null default now()
);

create table if not exists data_points (
  id             uuid primary key,
  label          text not null,
  value          text not null,
  market         market,
  life_stage     life_stage,
  source_publisher text,
  source_url     text,
  sort           int not null default 0,
  created_at     timestamptz not null default now()
);

-- --- Myths (belief vs evidence) ---------------------------------------------
insert into myths (id, life_stage, market, topic_domain, myth, reality, evidence_note, source_publisher, source_url) values
('f0000000-0000-0000-0000-000000000001', 'pregnancy_t1', null, 'nutritional',
 'You need to "eat for two" during pregnancy.',
 'No extra calories are needed for the first 6 months of pregnancy; only about 200 extra calories a day in the last trimester.',
 'Energy needs rise only modestly and late; "eating for two" is not supported.',
 'NHS', 'https://www.nhs.uk/pregnancy/keeping-well/vitamins-minerals-and-supplements/'),
('f0000000-0000-0000-0000-000000000002', 'pregnancy_t2', 'US', 'physical',
 'You should avoid exercise while pregnant.',
 'For a healthy pregnancy, regular moderate exercise is recommended and beneficial.',
 'Guidance actively encourages activity in uncomplicated pregnancies.',
 'ACOG', 'https://www.acog.org/womens-health/faqs/exercise-during-pregnancy'),
('f0000000-0000-0000-0000-000000000003', 'preconception', 'US', 'medical_clinical',
 'A little alcohol now and then is fine in pregnancy.',
 'There is no known safe amount of alcohol during pregnancy, and none is recommended when trying to conceive.',
 'Public-health guidance advises avoiding alcohol entirely.',
 'CDC', 'https://www.cdc.gov/alcohol-pregnancy/about/index.html'),
('f0000000-0000-0000-0000-000000000004', 'postpartum_early', 'CN', 'physical',
 'During confinement (zuo yuezi) you must avoid bathing and hair-washing.',
 'Rest and family support are valued, but avoiding bathing is a traditional practice, not a clinical requirement; keeping clean helps prevent infection.',
 'A traditional custom without clinical support; modern hygiene is encouraged.',
 'PMC / NHS', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC11608940/'),
('f0000000-0000-0000-0000-000000000005', 'postpartum_early', null, 'emotional_mental',
 'Feeling low after birth is "just the baby blues" and always passes on its own.',
 'The baby blues usually pass within two weeks, but low mood that persists can be postnatal depression, which affects more than 1 in 10 women and deserves support.',
 'Distinguishing transient blues from PND matters; help is available.',
 'NHS', 'https://www.nhs.uk/mental-health/conditions/post-natal-depression/'),
('f0000000-0000-0000-0000-000000000006', 'pregnancy_t1', null, 'medical_clinical',
 'Morning sickness only happens in the morning.',
 'Nausea and vomiting in pregnancy can happen at any time of day, and usually eases by around weeks 16–20.',
 'The name is misleading; timing varies.',
 'NHS', 'https://www.nhs.uk/pregnancy/related-conditions/common-symptoms/vomiting-and-morning-sickness/')
on conflict (id) do nothing;

-- --- Data points (by the numbers) ------------------------------------------
insert into data_points (id, label, value, market, life_stage, source_publisher, source_url, sort) values
('f1000000-0000-0000-0000-000000000001', 'Folic acid, daily (pre-conception to 12 weeks)', '400 µg', null, 'preconception', 'NHS / ACOG', 'https://www.nhs.uk/pregnancy/keeping-well/vitamins-minerals-and-supplements/', 1),
('f1000000-0000-0000-0000-000000000002', 'Vitamin D, daily in pregnancy', '10 µg', 'EU', 'pregnancy_t1', 'NHS', 'https://www.nhs.uk/pregnancy/keeping-well/vitamins-minerals-and-supplements/', 2),
('f1000000-0000-0000-0000-000000000003', 'Exclusive breastfeeding recommended', '6 months', null, 'postpartum_months_1_3', 'WHO', 'https://www.who.int/health-topics/breastfeeding', 3),
('f1000000-0000-0000-0000-000000000004', 'Women affected by postnatal depression (first year)', '>1 in 10', null, 'postpartum_early', 'NHS', 'https://www.nhs.uk/mental-health/conditions/post-natal-depression/', 4),
('f1000000-0000-0000-0000-000000000005', 'Chinese women observing zuo yuezi for ≥30 days', '~95%', 'CN', 'postpartum_early', 'PMC (peer-reviewed)', 'https://pmc.ncbi.nlm.nih.gov/articles/PMC12989433/', 5),
('f1000000-0000-0000-0000-000000000006', 'Universal group B strep screening (US)', '36–37 wks', 'US', 'pregnancy_t3', 'ACOG', 'https://www.acog.org/womens-health/faqs/group-b-strep-and-pregnancy', 6),
('f1000000-0000-0000-0000-000000000007', 'UK anomaly (anatomy) scan', '~20 wks', 'EU', 'pregnancy_t2', 'NHS', 'https://www.nhs.uk/pregnancy/your-pregnancy-care/20-week-screening-scan/', 7),
('f1000000-0000-0000-0000-000000000008', 'NHS postnatal check after birth', '6–8 wks', 'EU', 'postpartum_early', 'NHS', 'https://www.nhs.uk/conditions/baby/support-and-services/your-6-week-postnatal-check/', 8)
on conflict (id) do nothing;

commit;
