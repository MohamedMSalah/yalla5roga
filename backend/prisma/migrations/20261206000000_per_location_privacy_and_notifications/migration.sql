CREATE TYPE "saved_location_privacy" AS ENUM ('private', 'approximate', 'authorized_exact');

ALTER TABLE "users"
  ADD COLUMN "location_onboarding_completed" BOOLEAN NOT NULL DEFAULT false;

ALTER TABLE "user_notification_preferences"
  ADD COLUMN "invitation_notifications" BOOLEAN NOT NULL DEFAULT true;

ALTER TABLE "saved_locations"
  ADD COLUMN "privacy_mode" "saved_location_privacy" NOT NULL DEFAULT 'approximate';

CREATE TABLE "saved_location_group_permissions" (
  "saved_location_id" UUID NOT NULL,
  "user_id" VARCHAR(128) NOT NULL,
  "group_id" UUID NOT NULL,
  "privacy_mode" "saved_location_privacy" NOT NULL DEFAULT 'approximate',
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  "updated_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,

  CONSTRAINT "saved_location_group_permissions_pkey" PRIMARY KEY ("saved_location_id", "group_id"),
  CONSTRAINT "saved_location_group_permissions_saved_location_fkey"
    FOREIGN KEY ("user_id", "saved_location_id") REFERENCES "saved_locations"("user_id", "id") ON DELETE CASCADE ON UPDATE NO ACTION,
  CONSTRAINT "saved_location_group_permissions_group_member_fkey"
    FOREIGN KEY ("group_id", "user_id") REFERENCES "group_members"("group_id", "user_id") ON DELETE CASCADE ON UPDATE NO ACTION
);

CREATE INDEX "saved_location_group_permissions_user_id_group_id_idx"
  ON "saved_location_group_permissions"("user_id", "group_id");

-- Preserve existing explicit transportation, privacy, group exclusions, and onboarding completion.
UPDATE "users" u
SET "location_onboarding_completed" = true
WHERE EXISTS (SELECT 1 FROM "saved_locations" sl WHERE sl."user_id" = u."id")
   OR EXISTS (SELECT 1 FROM "default_starting_locations" dsl WHERE dsl."user_id" = u."id");

UPDATE "saved_locations" sl
SET "preferred_transport_mode" = u."default_transport_mode"
FROM "users" u
WHERE sl."user_id" = u."id"
  AND sl."preferred_transport_mode" IS NULL
  AND u."default_transport_mode" IS NOT NULL;

UPDATE "saved_locations" sl
SET "privacy_mode" = 'private'::"saved_location_privacy"
FROM "user_location_privacy" ulp
WHERE sl."user_id" = ulp."user_id"
  AND ulp."default_visibility" = 'hidden';

INSERT INTO "saved_location_group_permissions" ("saved_location_id", "user_id", "group_id", "privacy_mode")
SELECT sl."id", gp."user_id", gp."group_id",
  CASE
    WHEN gp."routing_usage_override" = false OR gp."visibility_override" = 'hidden'
      THEN 'private'::"saved_location_privacy"
    ELSE 'approximate'::"saved_location_privacy"
  END
FROM "group_location_privacy_overrides" gp
JOIN "saved_locations" sl ON sl."user_id" = gp."user_id"
ON CONFLICT ("saved_location_id", "group_id") DO NOTHING;

CREATE OR REPLACE FUNCTION v2_routing_allowed(participant uuid) RETURNS boolean LANGUAGE sql STABLE AS $$
 SELECT coalesce((SELECT p.participation_status='accepted' AND p.location_status='available' AND s.status='active' AND s.expires_at>statement_timestamp()
  AND CASE WHEN p.participant_type='manual' THEN p.manual_latitude IS NOT NULL AND p.location_expires_at>statement_timestamp()
  ELSE v2_session_access(s.id,p.user_id) AND CASE WHEN ov.id IS NOT NULL
   THEN gp.routing_usage_override IS DISTINCT FROM false AND ov.consent_policy_version='private-routing-v1' AND (ov.source_type<>'default_location' OR d.user_id IS NOT NULL)
   ELSE d.user_id IS NOT NULL AND CASE
     WHEN d.saved_location_id IS NOT NULL THEN COALESCE(slgp.privacy_mode, sl.privacy_mode, 'approximate'::"saved_location_privacy") <> 'private'::"saved_location_privacy"
     WHEN gp.routing_usage_override IS NOT NULL THEN gp.routing_usage_override
      AND gp.policy_version='smart-meetup-location-v1' AND gp.consent_at<=statement_timestamp()
     ELSE pr.automatic_routing_usage AND pr.consent_policy_version='smart-meetup-location-v1' AND pr.consent_at<=statement_timestamp()
   END END END
 FROM meetup_participants p JOIN meetup_sessions s ON s.id=p.meetup_session_id
 LEFT JOIN user_location_privacy pr ON pr.user_id=p.user_id
 LEFT JOIN group_location_privacy_overrides gp ON gp.group_id=s.group_id AND gp.user_id=p.user_id
 LEFT JOIN default_starting_locations d ON d.user_id=p.user_id
 LEFT JOIN saved_locations sl ON sl.user_id=d.user_id AND sl.id=d.saved_location_id
 LEFT JOIN saved_location_group_permissions slgp ON slgp.saved_location_id=sl.id AND slgp.group_id=s.group_id
 LEFT JOIN starting_location_overrides ov ON ov.meetup_session_id=s.id AND ov.user_id=p.user_id AND ov.expires_at>statement_timestamp()
 WHERE p.id=participant), false)
$$;

CREATE TRIGGER saved_location_group_permissions_inputs
  AFTER INSERT OR UPDATE OR DELETE ON "saved_location_group_permissions"
  FOR EACH ROW EXECUTE FUNCTION v2_input_change();
