ALTER TABLE user_fcm_tokens
  DROP CONSTRAINT IF EXISTS ck_user_fcm_tokens_renderer_version,
  ADD CONSTRAINT ck_user_fcm_tokens_renderer_version CHECK (renderer_version IN (1, 2, 3));
