-- Review photos use the existing private media upload and moderation boundary.
ALTER TYPE "media_assets_purpose" ADD VALUE 'review';

CREATE TABLE "place_review_images" (
  "id" UUID NOT NULL DEFAULT gen_random_uuid(),
  "review_id" UUID NOT NULL,
  "media_asset_id" UUID NOT NULL,
  "sort_order" INTEGER NOT NULL DEFAULT 0,
  "created_at" TIMESTAMPTZ(6) NOT NULL DEFAULT CURRENT_TIMESTAMP,
  CONSTRAINT "place_review_images_pkey" PRIMARY KEY ("id")
);
CREATE UNIQUE INDEX "place_review_images_media_asset_id_key"
  ON "place_review_images"("media_asset_id");
CREATE UNIQUE INDEX "place_review_images_review_id_media_asset_id_key"
  ON "place_review_images"("review_id", "media_asset_id");
CREATE INDEX "place_review_images_review_id_sort_order_idx"
  ON "place_review_images"("review_id", "sort_order");
ALTER TABLE "place_review_images" ADD CONSTRAINT "place_review_images_review_id_fkey"
  FOREIGN KEY ("review_id") REFERENCES "place_reviews"("id") ON DELETE CASCADE ON UPDATE NO ACTION;
ALTER TABLE "place_review_images" ADD CONSTRAINT "place_review_images_media_asset_id_fkey"
  FOREIGN KEY ("media_asset_id") REFERENCES "media_assets"("id") ON DELETE RESTRICT ON UPDATE NO ACTION;
