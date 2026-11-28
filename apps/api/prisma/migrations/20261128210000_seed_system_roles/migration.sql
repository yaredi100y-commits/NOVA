-- Seed the canonical NOVA system-role catalog. This creates role definitions only;
-- it deliberately does not grant any privileged role to a user.
INSERT INTO "roles" ("id", "code", "name", "description")
VALUES
  (gen_random_uuid(), 'MEMBER', 'Member', 'Standard authenticated platform member.'),
  (gen_random_uuid(), 'MODERATOR', 'Moderator', 'Reviews and acts on user-submitted moderation reports.'),
  (gen_random_uuid(), 'ADMINISTRATOR', 'Administrator', 'Performs approved platform administration tasks.'),
  (gen_random_uuid(), 'PLATFORM_OWNER', 'Platform Owner', 'Highest-trust platform role; provision only through a controlled operator procedure.')
ON CONFLICT ("code") DO NOTHING;
