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
-- username but never overwrite a password that may have been changed.
insert into users (id, email, username, pass_hash, role) values
  ('f0000000-0000-0000-0000-000000000001','bastien@bg.com','bastien','5f7b889b9a215886bfc253e9285649b5:17ce79cee256c4af869db95e7753601cfcf80bb3d3f503ab19da29ea37263e42b9b5c512d2efc9aae9b04e4601d1d3e5a4a9ece925f488364af5a69dc8d0bc96','admin'),
  ('f0000000-0000-0000-0000-000000000002','gabriela@bg.com','gabriella','48df82f09ddd2e7453cc8944f2abbd15:1903d1fda9df0ec84126b2cb41108e83d34eb50df6e18d1aab2863eb93b0bfb9971c0ba110232eeedb8fdd1cebbd0baa69114c7f1dfd2b1e96f56c93e50263b9','admin'),
  ('f0000000-0000-0000-0000-000000000003','jaidenlauckhk@gmail.com','jayden','85db5326c02015e3e44aa0dccf7ee50f:9afea5b74e5d213123df2d78f17ff6c4bf46fc4167074f61d127190a5de40c0af3ea53039e0c53896adcf871ef6fcdc584bc0c0f20c4034fb34c45aa124d954e','admin')
on conflict (email) do update set role = 'admin', username = excluded.username;
