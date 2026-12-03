BEGIN;

-- Keep the API's independent notification controls in the normalized V2 settings row.
ALTER TABLE user_notification_preferences
  ADD COLUMN mentions_enabled boolean NOT NULL DEFAULT true,
  ADD COLUMN mention_priority boolean NOT NULL DEFAULT true,
  ADD COLUMN reminders_enabled boolean NOT NULL DEFAULT true,
  ADD COLUMN attendance_enabled boolean NOT NULL DEFAULT true,
  ADD COLUMN lock_screen_preview boolean NOT NULL DEFAULT false;

ALTER TABLE user_fcm_tokens
  ADD COLUMN renderer_version smallint NOT NULL DEFAULT 1,
  ADD CONSTRAINT ck_user_fcm_tokens_renderer_version CHECK (renderer_version IN (1, 2));

COMMIT;
