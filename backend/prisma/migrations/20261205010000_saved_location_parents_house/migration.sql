ALTER TYPE "saved_locations_location_type" ADD VALUE 'parents_house';

ALTER TABLE "saved_locations" ADD COLUMN "last_client_edit_id" UUID;
