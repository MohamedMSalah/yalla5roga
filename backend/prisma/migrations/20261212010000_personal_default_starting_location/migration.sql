BEGIN;

-- The prior location settings migration normalized owners with any personal
-- location. Remaining bookmark defaults belong to owners with none.
DELETE FROM default_starting_locations
WHERE saved_location_id IS NULL;

-- Preserve the existing ownership foreign key, primary key and deferred
-- default invariant. The exclusive-source check also excludes saved_place_id.
ALTER TABLE default_starting_locations
  ADD CONSTRAINT default_is_personal_location CHECK (saved_location_id IS NOT NULL);

COMMIT;
