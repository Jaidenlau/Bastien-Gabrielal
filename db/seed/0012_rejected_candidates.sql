-- 0012_rejected_candidates.sql — the rejection ledger / "trash bin" (ADDITIVE, idempotent)
-- =============================================================================
-- Until now, when the pipeline rejected a candidate it discarded it in memory and
-- wrote nothing — so there was no way to see what was denied or why. This table is
-- where every rejection is now recorded (see app/scripts/ingest.mjs). The audit
-- page reads it as a visible trash bin. Reasons:
--   unretrievable_source  — the source page couldn't be fetched
--   ungrounded_quote      — the drafted quote was NOT found verbatim in the source
--   failed_entailment     — grounded, but the adversarial verifier scored it < 0.70
--   duplicate             — the same fact is already in the base
-- =============================================================================

create table if not exists rejected_candidates (
  id                    uuid primary key default gen_random_uuid(),
  statement             text,
  quote                 text,
  market                market,
  life_stage            life_stage,
  topic_domain          topic_domain,
  source_publisher      text,
  source_url            text,
  reason                text not null,
  reason_detail         text,
  entailment_confidence real,
  created_at            timestamptz not null default now()
);
create index if not exists rejected_reason_idx on rejected_candidates(reason);

-- Illustrative sample so the trash bin is populated before the pipeline runs at
-- scale. These are representative of what the four gates actually filter out.
-- Fixed ids keep this insert idempotent.
insert into rejected_candidates
  (id, statement, quote, market, life_stage, topic_domain, source_publisher, source_url, reason, reason_detail, entailment_confidence)
values
-- ungrounded: the quote wasn't verbatim in the page (paraphrased / invented)
('d0000000-0000-0000-0000-000000000001','Eating six dates a day from 36 weeks makes labour shorter and reduces the need for induction.','dates shorten labor and reduce inductions',NULL,'pregnancy_t3','nutritional','Wellness blog','https://example-wellness-blog.test/dates-labour','ungrounded_quote','Drafted quote not found verbatim in the source; the page only carried an anecdote, not this wording.',NULL),
('d0000000-0000-0000-0000-000000000002','Raspberry leaf tea in the third trimester tones the uterus and speeds up labour.','raspberry leaf tea tones the uterus',NULL,'pregnancy_t3','nutritional','Parenting forum thread','https://example-forum.test/t/raspberry-leaf','ungrounded_quote','Source is user discussion; no verbatim clinical statement to ground against.',NULL),
('d0000000-0000-0000-0000-000000000003','Postpartum belly binding for 40 days permanently restores the abdominal muscles.','belly binding permanently restores the core',NULL,'postpartum_early','physical','Lifestyle magazine','https://example-magazine.test/belly-binding','ungrounded_quote','Quote paraphrased from a product testimonial; not present in the text.',NULL),
('d0000000-0000-0000-0000-000000000004','A single ultrasound can reliably predict the exact birth date.','ultrasound predicts the exact due date',NULL,'pregnancy_t2','medical_clinical','Content-farm article','https://example-content-farm.test/ultrasound-date','ungrounded_quote','Statement contradicts the cited source and the quote is not verbatim.',NULL),
-- failed_entailment: grounded quote existed, but the adversarial verifier scored it low
('d0000000-0000-0000-0000-000000000010','Taking this prenatal supplement guarantees a healthy baby.','clinically proven for a healthy baby',NULL,'pregnancy_t1','nutritional','Supplement brand site','https://example-brand.test/prenatal','failed_entailment','Marketing claim; the quote does not support the absolute "guarantees" wording.',0.14),
('d0000000-0000-0000-0000-000000000011','Colostrum harvesting before birth is recommended for every pregnancy.','some people express colostrum before birth',NULL,'pregnancy_t3','nutritional','Blog post','https://example-blog.test/colostrum','failed_entailment','Quote describes an option, not a universal recommendation; over-generalised.',0.33),
('d0000000-0000-0000-0000-000000000012','Placenta encapsulation prevents postpartum depression.','some mothers report feeling better',NULL,'postpartum_early','emotional_mental','Wellness site','https://example-wellness.test/placenta','failed_entailment','Causal claim unsupported by the quote; verifier flagged the leap.',0.09),
('d0000000-0000-0000-0000-000000000013','You must avoid all seafood during pregnancy.','limit high-mercury fish during pregnancy',NULL,'pregnancy_t2','nutritional','Aggregator article','https://example-aggregator.test/seafood','failed_entailment','Overstates the source, which limits specific fish rather than banning all seafood.',0.41),
('d0000000-0000-0000-0000-000000000014','Bed rest is the best treatment for most pregnancy complications.','rest may be advised in some situations',NULL,'pregnancy_t3','medical_clinical','Older health article','https://example-health.test/bed-rest','failed_entailment','Quote is conditional; claim generalises well beyond what is entailed.',0.27),
('d0000000-0000-0000-0000-000000000015','Confinement requires staying indoors for a full month with no exceptions.','many families observe a rest period after birth',NULL,'postpartum_early','social_support','Travel/culture blog','https://example-culture.test/confinement','failed_entailment','Absolute "no exceptions" not supported; source describes a common practice.',0.38),
-- duplicate: the fact is already published in the base
('d0000000-0000-0000-0000-000000000020','Women planning pregnancy should take 400 micrograms of folic acid daily.','400 micrograms of folic acid daily','US','pregnancy_t1','nutritional','Health portal','https://example-portal.test/folic','duplicate','Same fact already published for the US market (ACOG folic-acid claim).',0.95),
('d0000000-0000-0000-0000-000000000021','Exclusive breastfeeding is recommended for about the first six months.','exclusive breastfeeding for the first six months','US','postpartum_months_1_3','nutritional','News explainer','https://example-news.test/breastfeeding','duplicate','Duplicates the existing CDC/WHO breastfeeding claim.',0.96),
('d0000000-0000-0000-0000-000000000022','The whooping cough vaccine is advised during pregnancy.','pertussis vaccine in pregnancy','AU','pregnancy_t2','medical_clinical','Clinic blog','https://example-clinic.test/whooping','duplicate','Already covered by the AU pertussis vaccination claim.',0.93),
-- unretrievable_source: the page itself could not be fetched
('d0000000-0000-0000-0000-000000000030',NULL,NULL,NULL,NULL,NULL,'Paywalled journal','https://example-journal.test/article/12345','unretrievable_source','HTTP 403 — content behind a paywall; no text to draft or ground from.',NULL),
('d0000000-0000-0000-0000-000000000031',NULL,NULL,NULL,NULL,NULL,'Government PDF (broken link)','https://example-gov.test/guideline.pdf','unretrievable_source','HTTP 404 — link moved; queued for a refreshed URL.',NULL),
('d0000000-0000-0000-0000-000000000032',NULL,NULL,NULL,NULL,NULL,'Hospital site','https://example-hospital.test/maternity','unretrievable_source','robots.txt disallows fetching; excluded from ingestion.',NULL),
('d0000000-0000-0000-0000-000000000033',NULL,NULL,NULL,NULL,NULL,'Regional health authority','https://example-region.test/pregnancy','unretrievable_source','Timed out after retries; will be retried on the next run.',NULL)
on conflict (id) do nothing;
