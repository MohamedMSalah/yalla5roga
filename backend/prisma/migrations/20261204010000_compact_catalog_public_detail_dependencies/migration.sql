BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '2min';

-- Gallery credits and the approved global brand logo are part of the compact projection.
CREATE OR REPLACE FUNCTION v2_catalog_media_dependencies() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE old_asset uuid; new_asset uuid;
BEGIN
 IF TG_TABLE_NAME='media_assets' THEN
   new_asset:=NEW.id;
 ELSE
   IF TG_OP<>'INSERT' THEN old_asset:=OLD.media_asset_id; END IF;
   IF TG_OP<>'DELETE' THEN new_asset:=NEW.media_asset_id; END IF;
 END IF;
 PERFORM v2_log_catalog_batch('place',ARRAY(
   SELECT DISTINCT i.place_id::text FROM place_images i JOIN places p ON p.id=i.place_id
   WHERE i.media_asset_id IN(old_asset,new_asset) AND i.publication_status='published' AND i.identity_status='verified'
     AND p.publication_status='published' AND p.eligibility_status='eligible' ORDER BY i.place_id::text));
 PERFORM v2_log_catalog_batch('brand',ARRAY(
   SELECT DISTINCT a.brand_id::text FROM brand_assets a JOIN brands b ON b.id=a.brand_id
   WHERE a.media_asset_id IN(old_asset,new_asset) AND a.country_id IS NULL AND a.asset_type='logo'
     AND a.is_active AND a.identity_status='verified' AND b.is_active ORDER BY a.brand_id::text));
 RETURN NULL;
END $$;

DROP TRIGGER catalog_media_rights ON media_provenance;
CREATE TRIGGER catalog_media_rights
 AFTER INSERT OR DELETE OR UPDATE OF media_asset_id,rights_status,availability_status,provider,
   source_url,license,license_url,attribution,checked_at ON media_provenance
 FOR EACH ROW EXECUTE FUNCTION v2_catalog_media_dependencies();

-- A single existing definition revision also schedules the first upgraded pack
-- when a previous publisher already published the same catalog head.
SELECT v2_log_catalog_batch('country',ARRAY(SELECT id::text FROM countries WHERE is_active ORDER BY id));

COMMIT;
