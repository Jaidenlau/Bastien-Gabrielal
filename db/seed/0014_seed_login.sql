-- 0014_seed_login.sql — a ready-to-use login (idempotent)
-- =============================================================================
-- So the site is accessible even before anyone signs up. The password is stored
-- exactly as lib/auth.ts hashPassword() produces it: scrypt(pw, salt, 64) as
-- "salt:hash". Credentials:  bastien@bg.com  /  Bastien2026
-- Change or remove this later once real accounts are created.
-- =============================================================================
insert into users (id, email, pass_hash) values
  ('f0000000-0000-0000-0000-000000000001',
   'bastien@bg.com',
   '76e2a07941e9835b79132d230260bcd7:cb605e2362442c4d0aa011b8a0969198f7f6490517a863eb9966ea050d1a2f5bae3afa3ce7b8851065770274d67fe706cbd6b4eaaf1536c292248b0a432e7a7d')
on conflict (email) do nothing;
