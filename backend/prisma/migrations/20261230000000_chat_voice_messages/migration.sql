ALTER TABLE "chat_messages"
  ADD COLUMN "message_type" VARCHAR(16) NOT NULL DEFAULT 'text',
  ADD COLUMN "audio_media_id" UUID,
  ADD COLUMN "audio_duration_ms" INTEGER,
  ADD COLUMN "audio_waveform" JSONB;

ALTER TABLE "chat_messages"
  ADD CONSTRAINT "chat_messages_message_type_check"
    CHECK ("message_type" IN ('text', 'voice')),
  ADD CONSTRAINT "chat_messages_audio_duration_ms_check"
    CHECK ("audio_duration_ms" IS NULL OR ("audio_duration_ms" >= 500 AND "audio_duration_ms" <= 300000)),
  ADD CONSTRAINT "chat_messages_audio_media_id_fkey"
    FOREIGN KEY ("audio_media_id") REFERENCES "media_assets"("id")
    ON DELETE SET NULL ON UPDATE NO ACTION;

CREATE INDEX "chat_messages_audio_media_id_idx" ON "chat_messages"("audio_media_id");
