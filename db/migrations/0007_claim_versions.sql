-- =============================================================================
-- Migration 0007 — per-claim version history (audit trail)
-- =============================================================================
-- Every change to a claim (created, re-verified, rating changed, edited) is
-- snapshotted here, so the team can answer "why did you say X in March and Y in
-- June" — for clinicians, investor diligence, and legal defensibility.
-- A trigger records each row automatically; existing claims are backfilled with
-- a 'created' version. Idempotent.
-- =============================================================================

create table if not exists claim_versions (
  id                    uuid primary key default gen_random_uuid(),
  claim_id              uuid not null,
  version               int not null,
  statement             text,
  evidence_level        text,
  status                text,
  reviewer              text,
  entailment_confidence real,
  change_kind           text,             -- 'created' | 'updated'
  changed_at            timestamptz not null default now()
);
create index if not exists claim_versions_idx on claim_versions (claim_id, version desc);

create or replace function record_claim_version() returns trigger as $$
declare v int;
begin
  select coalesce(max(version), 0) + 1 into v from claim_versions where claim_id = new.id;
  insert into claim_versions
    (claim_id, version, statement, evidence_level, status, reviewer, entailment_confidence, change_kind)
  values
    (new.id, v, new.statement, new.evidence_level::text, new.status::text, new.reviewer,
     new.entailment_confidence, case when tg_op = 'INSERT' then 'created' else 'updated' end);
  return new;
end;
$$ language plpgsql;

drop trigger if exists claims_version_trg on claims;
create trigger claims_version_trg after insert or update on claims
  for each row execute function record_claim_version();

-- Backfill a baseline version for claims that predate the trigger.
insert into claim_versions (claim_id, version, statement, evidence_level, status, reviewer, entailment_confidence, change_kind)
select c.id, 1, c.statement, c.evidence_level::text, c.status::text, c.reviewer, c.entailment_confidence, 'created'
from claims c
where not exists (select 1 from claim_versions cv where cv.claim_id = c.id);
