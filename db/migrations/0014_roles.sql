-- =============================================================================
-- Migration 0014 — user roles & usernames (admin vs viewer)
-- =============================================================================
-- Viewers (the default) see the consumer product; admins additionally see the
-- business tools and the console. Login accepts a username or an email.
-- Idempotent. Seeds the three admin accounts (Bastien, Gabriela, Jayden).
-- =============================================================================
alter table users add column if not exists role text not null default 'viewer';
alter table users add column if not exists username text;
create unique index if not exists users_username_key on users (lower(username));

-- Seed / upgrade the admin team. On an existing account we grant admin + set the
-- password. Login is email + password only; we clear any usernames that were set,
-- and remove the stale placeholder gabriela@bg.com so the correctly-spelled
-- gabriella@bg.com seeds cleanly (new password: Gabriella2026).
delete from users where email = 'gabriela@bg.com';
insert into users (id, email, username, pass_hash, role) values
  ('f0000000-0000-0000-0000-000000000001','bastien@bg.com',null,'5f7b889b9a215886bfc253e9285649b5:17ce79cee256c4af869db95e7753601cfcf80bb3d3f503ab19da29ea37263e42b9b5c512d2efc9aae9b04e4601d1d3e5a4a9ece925f488364af5a69dc8d0bc96','admin'),
  ('f0000000-0000-0000-0000-000000000002','gabriella@bg.com',null,'64a7915abfb3a7fdd51bcc0a99258382:06c3d50d0268db8da58fcd1cdf336c0df099ad7f5c404039558d19a85088903e96376906467d28d020e8aa554c9765dab1b97c711210b89651428f59ce8658ad','admin'),
  ('f0000000-0000-0000-0000-000000000003','jaidenlauckhk@gmail.com',null,'85db5326c02015e3e44aa0dccf7ee50f:9afea5b74e5d213123df2d78f17ff6c4bf46fc4167074f61d127190a5de40c0af3ea53039e0c53896adcf871ef6fcdc584bc0c0f20c4034fb34c45aa124d954e','admin')
on conflict (email) do update set role = 'admin', username = null;
