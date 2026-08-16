-- =============================================================================
-- 0019_community_voice.sql — curated "community voice" seed (ADDITIVE, idempotent)
-- =============================================================================
-- A hand-curated, PARAPHRASED first set of what people say on forums and social
-- platforms across the four markets. Nothing here is a real person's post — each
-- row is a de-identified theme. Each carries a verdict measured ONLY against our
-- verified base: the 7 rows linked to a real claim are graded supported / mixed /
-- contradicted; the rest are honestly 'unverified' (= no verified entry yet),
-- which is exactly the queue of what to verify next. Safe to re-run.
-- =============================================================================
begin;

insert into community_signals
  (id, belief, summary, market, topic_domain, life_stage, platforms, prevalence, sentiment, verdict, evidence_note, linked_claim_id, example_paraphrase, sort)
values
-- ===== EVIDENCE-CHECKED (linked to a verified claim) =====
('d1000000-0000-0000-0000-000000000001',
 'If the baby is kicking less, it is fine to lie down, drink something cold or sweet, and wait until the next day to call.',
 'A very common "tips to get baby moving" thread; people swap home tricks and reassure each other to wait.',
 null, 'physical', 'pregnancy_t3', array['Reddit','What to Expect','Facebook'], 'common', 'reassuring but risky',
 'contradicted',
 'Verified guidance is the opposite: never wait. Contact your maternity unit straight away if movements slow, stop or change — at any time, day or night.',
 'c3000000-0000-0000-0000-000000000003',
 'Everyone told me to have juice and lie on my side and count — if it is still low then go in.', 10),

('d1000000-0000-0000-0000-000000000002',
 'Feeling tearful, low or anxious in the first couple of weeks after birth — is that normal, or is something wrong with me?',
 'Recurring "is this normal" postpartum-mood thread; lots of relief when others say they felt it too.',
 null, 'emotional_mental', 'postpartum_early', array['Reddit','Instagram','Facebook'], 'dominant', 'anxious, seeking reassurance',
 'supported',
 'Verified guidance agrees the "baby blues" are very common in the first weeks and usually pass — but low mood that lasts longer may be postnatal depression and should be raised with a clinician.',
 'c3000000-0000-0000-0000-000000000007',
 'Week one I cried at everything. Reading that it is normal helped, but I did not know when to actually worry.', 20),

('d1000000-0000-0000-0000-000000000003',
 'Will the nausea ever stop? People say it usually eases by the second trimester.',
 'Frequent first-trimester survival thread trading anti-nausea tips.',
 null, 'medical_clinical', 'pregnancy_t1', array['Reddit','What to Expect','TikTok'], 'dominant', 'exhausted, hopeful',
 'supported',
 'Consistent with verified guidance: nausea and vomiting in early pregnancy is common and, for most people, settles by around the second trimester (roughly 12–16 weeks).',
 'c3000000-0000-0000-0000-00000000000e',
 'Told myself "just make it to 12 weeks" — and around then it really did lift.', 30),

('d1000000-0000-0000-0000-000000000004',
 'Should every pregnant person take an iron supplement to avoid becoming anaemic?',
 'Supplement threads where people recommend iron to each other by default.',
 null, 'nutritional', 'pregnancy_t2', array['Reddit','Instagram','Facebook'], 'common', 'well-meaning',
 'mixed',
 'Partly. Verified guidance recommends iron-rich foods, and an iron supplement only if levels are found to be low — it is clinician-advised, not automatic for everyone.',
 'c3000000-0000-0000-0000-00000000000b',
 'I just started taking iron because my group chat said to — did not test first.', 40),

('d1000000-0000-0000-0000-000000000005',
 'Any bleeding or spotting in early pregnancy means I am losing the baby.',
 'High-anxiety threads where early spotting is read as the worst case.',
 null, 'medical_clinical', 'pregnancy_t1', array['Reddit','What to Expect','Facebook'], 'common', 'frightened',
 'mixed',
 'Not necessarily. Bleeding has many causes and does not always mean miscarriage — but verified guidance is clear you should contact a midwife or GP as soon as possible about any bleeding, so it can be checked.',
 'c3000000-0000-0000-0000-000000000002',
 'I panicked at some spotting and assumed the worst — it turned out harmless, but I was right to call.', 50),

('d1000000-0000-0000-0000-000000000006',
 'After a c-section, when can I lift things, drive, or get back to exercise?',
 'Recovery-timeline threads comparing when people resumed normal activity.',
 null, 'physical', 'postpartum_early', array['Reddit','Facebook','What to Expect'], 'common', 'impatient to recover',
 'supported',
 'Verified guidance: a caesarean takes longer to recover from than a vaginal birth — avoid heavy lifting and strenuous activity for about six weeks, and follow your care team''s advice.',
 'c3000000-0000-0000-0000-00000000000a',
 'Wish I had known it is really a 6-week thing — I overdid it at week 2 and paid for it.', 60),

('d1000000-0000-0000-0000-000000000007',
 '坐月子 (zuo yuezi): you must stay in bed for a month, avoid washing your hair or showering, and keep away from cold air and cold water.',
 'A dominant Chinese-market postpartum topic; strong family pressure and long do/do-not lists.',
 'CN', 'social_support', 'postpartum_early', array['宝宝树 (Babytree)','小红书 (RED)','妈妈网'], 'dominant', 'dutiful, sometimes conflicted',
 'mixed',
 'Mixed. The core of confinement — rest, and family taking over chores — aligns with verified guidance on recovery and support. But strict bans (not washing, avoiding all cold) are traditional practice, not evidence-based, and hygiene still matters after birth.',
 'c3000000-0000-0000-0000-00000000000d',
 'My mother-in-law will not let me shower for weeks. I want to respect the tradition but it does not feel right.', 70),

-- ===== FLAGGED TO VERIFY (unverified = no verified entry yet → the roadmap) =====
('d1000000-0000-0000-0000-000000000008',
 'Drinking castor oil at the end of pregnancy will bring on labour naturally.',
 'A classic "natural induction" thread that resurfaces constantly near the due date.',
 null, 'medical_clinical', 'pregnancy_t3', array['TikTok','Reddit','Facebook','Instagram'], 'common', 'impatient, eager to meet baby',
 'unverified',
 'Widely repeated online. No verified entry in our base yet — queued for verification against clinical guidance before we say anything for or against it.',
 null,
 'My cousin swears the castor-oil "shake" worked for her at 40 weeks.', 110),

('d1000000-0000-0000-0000-000000000009',
 'Eating pineapple, dates, or spicy food will trigger labour.',
 'Food-to-induce threads, often light-hearted but taken seriously near term.',
 null, 'nutritional', 'pregnancy_t3', array['TikTok','Instagram','What to Expect'], 'common', 'hopeful, playful',
 'unverified',
 'A popular belief with little behind it. Not yet verified in our base — flagged so we can add a sourced entry.',
 null,
 'On my due date I ate a whole pineapple and the spiciest curry I could find. Baby stayed put.', 120),

('d1000000-0000-0000-0000-00000000000a',
 'Raspberry leaf tea in the third trimester tones the uterus and shortens labour.',
 'A staple UK/EU forum recommendation passed between expectant parents.',
 'EU', 'nutritional', 'pregnancy_t3', array['Mumsnet','Reddit','Instagram'], 'common', 'proactive',
 'unverified',
 'Commonly recommended; the evidence is limited and mixed. No verified entry yet — on our list to check against guidance.',
 null,
 'Started the tea at 34 weeks because Mumsnet swears by it.', 130),

('d1000000-0000-0000-0000-00000000000b',
 'You are eating for two now, so you need roughly double the calories.',
 'Well-meaning advice from family and comment sections.',
 null, 'nutritional', 'pregnancy_t2', array['Facebook','Instagram','Reddit'], 'common', 'permission-giving',
 'unverified',
 'A myth in most guidance (extra needs are modest and mainly later in pregnancy). We do not have a verified entry stating this yet — flagged to add one.',
 null,
 'Everyone kept telling me to eat for two, so I did — my midwife gently corrected me.', 140),

('d1000000-0000-0000-0000-00000000000c',
 'Do not raise your arms above your head while pregnant or the cord will wrap around the baby''s neck.',
 'A persistent inter-generational belief, still repeated in family chats and short videos.',
 'CN', 'physical', 'pregnancy_t3', array['小红书 (RED)','抖音 (Douyin)','宝宝树 (Babytree)'], 'emerging', 'cautious, deferential to elders',
 'unverified',
 'A traditional belief with no known mechanism. Not yet verified in our base — queued to address directly.',
 null,
 'My grandmother told me to stop hanging laundry because of the cord. I did not know what to believe.', 150),

('d1000000-0000-0000-0000-00000000000d',
 'After birth you need paid "pelvic repair" (骨盆修复) and "bone-closing" treatments to get your body back.',
 'Heavily marketed on Chinese social platforms by postpartum centres and influencers.',
 'CN', 'physical', 'postpartum_months_1_3', array['小红书 (RED)','宝宝树 (Babytree)','抖音 (Douyin)'], 'common', 'pressured, appearance-focused',
 'unverified',
 'A large commercial trend. We have no verified entry on these specific services yet — flagged both as a claim to check and as a market/opportunity signal.',
 null,
 'Every 月子中心 (confinement centre) pushed a 骨盆修复 package. I could not tell what was real.', 160),

('d1000000-0000-0000-0000-00000000000e',
 'Taking your placenta as capsules after birth boosts mood, milk supply, and energy.',
 'A wellness-influencer trend, especially in the US.',
 'US', 'emotional_mental', 'postpartum_early', array['Instagram','TikTok','Reddit'], 'emerging', 'wellness-seeking',
 'unverified',
 'Popular in some circles; the claimed benefits are not established. No verified entry yet — on the list to check.',
 null,
 'My doula offered encapsulation and a lot of the moms in my group did it.', 170),

('d1000000-0000-0000-0000-00000000000f',
 'My newborn wants to feed constantly in the evening, so my milk supply must be too low.',
 'Late-night breastfeeding-panic threads; a common reason people reach for formula.',
 null, 'nutritional', 'postpartum_early', array['Reddit','What to Expect','Facebook'], 'dominant', 'exhausted, self-doubting',
 'unverified',
 'Cluster feeding is usually normal newborn behaviour rather than a supply problem — but we do not have a verified entry on this yet. Flagged to add, as it drives real decisions.',
 null,
 'The 6pm–10pm marathon feeds made me sure I was not making enough. I nearly gave up.', 180),

('d1000000-0000-0000-0000-000000000010',
 'My hair is falling out in clumps a few months after birth — is something wrong?',
 'Reassurance threads around the 3–4 month mark.',
 null, 'hormonal', 'postpartum_months_1_3', array['Reddit','Instagram','TikTok'], 'common', 'alarmed then relieved',
 'unverified',
 'Very commonly reported and generally a normal hormonal shift — but not yet captured as a verified entry. Flagged to add.',
 null,
 'Handfuls in the shower at 4 months freaked me out until I saw everyone else posting the same.', 190),

('d1000000-0000-0000-0000-000000000011',
 'Is letting a baby "cry it out" to sleep-train them harmful, or is it fine?',
 'A polarising, recurring debate with strong camps on both sides.',
 'US', 'emotional_mental', 'postpartum_months_4_12', array['Reddit','Facebook','Instagram'], 'dominant', 'divided, judgemental',
 'unverified',
 'Genuinely contested and emotive. We have no verified entry yet — a careful, well-sourced one would be high value given how divided the conversation is.',
 null,
 'Half my group says it saved their sanity, the other half says it is cruel. No one cites anything.', 200),

('d1000000-0000-0000-0000-000000000012',
 'Wrapping or binding your belly right after birth flattens your stomach and speeds "bounce back".',
 'A product-driven belief across belly-wrap brands and influencers.',
 null, 'physical', 'postpartum_early', array['Instagram','TikTok','小红书 (RED)'], 'common', 'appearance-pressured',
 'unverified',
 'A large product category built on this claim. Not yet verified — flagged as both a claim to check and a competitor/market signal.',
 null,
 'Every ad in my feed post-birth was a waist wrap promising my old body back.', 210),

('d1000000-0000-0000-0000-000000000013',
 'One bite of deli meat, soft cheese, or sushi will harm the baby.',
 'Anxious food-safety threads; people report fear and guilt over accidental bites.',
 'AU', 'nutritional', 'pregnancy_t2', array['Reddit','Facebook','Kidspot'], 'common', 'guilty, anxious',
 'unverified',
 'Food-safety guidance is real but nuanced, and the fear online often outruns it. No verified entry yet — flagged so we can give a calm, sourced answer.',
 null,
 'I cried after eating a ham sandwich before I realised. The forums made it sound catastrophic.', 220),

('d1000000-0000-0000-0000-000000000014',
 'The nub theory, skull theory, baking-soda test, or how you are carrying can predict the baby''s sex.',
 'Playful but earnest guessing threads long before any scan.',
 null, 'medical_clinical', 'pregnancy_t1', array['TikTok','What to Expect','Reddit','宝宝树 (Babytree)'], 'common', 'curious, playful',
 'unverified',
 'Entertainment more than evidence. Not verified in our base — a light, clear entry would settle a very common question.',
 null,
 'The whole group analysed my 12-week nub photo like detectives.', 230)
on conflict (id) do nothing;

commit;
