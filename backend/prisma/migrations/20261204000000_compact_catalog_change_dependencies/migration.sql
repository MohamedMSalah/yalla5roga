BEGIN;
SET LOCAL lock_timeout = '5s';
SET LOCAL statement_timeout = '2min';

-- Record every public projection dependency in the existing ordered V2 feed.
-- Fan-out updates allocate one contiguous revision range, then write it as a set.
CREATE FUNCTION v2_log_catalog_batch(entity catalog_changes_entity_type, keys text[])
RETURNS void LANGUAGE plpgsql AS $$
DECLARE gen uuid; ending bigint; total integer;
BEGIN
 total:=cardinality(keys);
 IF total IS NULL OR total=0 THEN RETURN; END IF;
 UPDATE catalog_state SET revision=revision+total WHERE catalog_key='places'
   RETURNING generation_id,revision INTO STRICT gen,ending;
 INSERT INTO catalog_changes(generation_id,revision,entity_type,entity_id,operation)
   SELECT gen,ending-total+ordinal,entity,key,'upsert' FROM unnest(keys) WITH ORDINALITY AS ids(key,ordinal);
END $$;
REVOKE ALL ON FUNCTION v2_log_catalog_batch(catalog_changes_entity_type,text[]) FROM PUBLIC;

-- Store the parent while it is still available, including image deletion and relinking.
DROP TRIGGER catalog_image ON place_images;
CREATE TRIGGER catalog_image AFTER INSERT OR UPDATE OR DELETE ON place_images
 FOR EACH ROW EXECUTE FUNCTION v2_catalog_entry('place','place_id','child');
CREATE TRIGGER catalog_governorate_alias AFTER INSERT OR UPDATE OR DELETE ON governorate_aliases
 FOR EACH ROW EXECUTE FUNCTION v2_catalog_entry('governorate','governorate_id','child');
CREATE TRIGGER catalog_area_alias AFTER INSERT OR UPDATE OR DELETE ON area_aliases
 FOR EACH ROW EXECUTE FUNCTION v2_catalog_entry('area','area_id','child');
CREATE TRIGGER catalog_brand_alias AFTER INSERT OR UPDATE OR DELETE ON brand_aliases
 FOR EACH ROW EXECUTE FUNCTION v2_catalog_entry('brand','brand_id','child');

-- Only installed triggers can invoke the owner-only revision writer. A
-- restricted runtime role can still mutate the catalog rows it can access.
CREATE FUNCTION v2_catalog_public_dependencies() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE area_ids uuid[]; governorate_ids uuid[]; category_ids text[]; brand_ids uuid[];
BEGIN
 CASE TG_TABLE_NAME
 WHEN 'countries' THEN
   SELECT array_agg(id ORDER BY id) INTO governorate_ids FROM governorates WHERE country_id=NEW.id AND status='verified';
   SELECT array_agg(id ORDER BY id) INTO area_ids FROM areas WHERE governorate_id=ANY(governorate_ids) AND status='verified';
   SELECT array_agg(brand_id ORDER BY brand_id) INTO brand_ids FROM brand_markets WHERE country_id=NEW.id AND is_active;
 WHEN 'governorates' THEN
   SELECT array_agg(id ORDER BY id) INTO area_ids FROM areas WHERE governorate_id=NEW.id AND status='verified';
 WHEN 'areas' THEN
   area_ids:=ARRAY[NEW.id];
 WHEN 'category_groups' THEN
   SELECT array_agg(id ORDER BY id) INTO category_ids FROM place_categories WHERE category_group_id=NEW.id AND is_active;
 WHEN 'place_categories' THEN
   category_ids:=ARRAY[NEW.id]::text[];
 WHEN 'vibes' THEN
   PERFORM v2_log_catalog_batch('place',ARRAY(
     SELECT p.id::text FROM place_vibes v JOIN places p ON p.id=v.place_id WHERE v.vibe_id=NEW.id
       AND p.publication_status='published' AND p.eligibility_status='eligible' ORDER BY p.id));
 WHEN 'brands' THEN
   brand_ids:=ARRAY[NEW.id];
 WHEN 'brand_markets' THEN
   IF TG_OP='DELETE' THEN brand_ids:=ARRAY[OLD.brand_id];
   ELSIF TG_OP='INSERT' THEN brand_ids:=ARRAY[NEW.brand_id];
   ELSE brand_ids:=ARRAY[OLD.brand_id,NEW.brand_id]; END IF;
 END CASE;

 IF TG_TABLE_NAME='countries' THEN
   PERFORM v2_log_catalog_batch('governorate',governorate_ids::text[]);
   PERFORM v2_log_catalog_batch('brand',brand_ids::text[]);
 END IF;
 IF TG_TABLE_NAME IN ('countries','governorates') THEN
   PERFORM v2_log_catalog_batch('area',area_ids::text[]);
 END IF;
 IF TG_TABLE_NAME='category_groups' THEN
   PERFORM v2_log_catalog_batch('category',category_ids);
 END IF;
 IF area_ids IS NOT NULL OR category_ids IS NOT NULL OR brand_ids IS NOT NULL THEN
   PERFORM v2_log_catalog_batch('place',ARRAY(
     SELECT p.id::text FROM places p
       WHERE (p.area_id=ANY(area_ids) OR p.category_id=ANY(category_ids) OR p.brand_id=ANY(brand_ids))
       AND p.publication_status='published' AND p.eligibility_status='eligible' ORDER BY p.id));
 END IF;
 RETURN NULL;
END $$;

REVOKE ALL ON FUNCTION v2_catalog_public_dependencies() FROM PUBLIC;

CREATE TRIGGER catalog_country_dependencies AFTER UPDATE OF is_active ON countries
 FOR EACH ROW WHEN (OLD.is_active IS DISTINCT FROM NEW.is_active) EXECUTE FUNCTION v2_catalog_public_dependencies();
CREATE TRIGGER catalog_governorate_dependencies AFTER UPDATE OF status,country_id ON governorates
 FOR EACH ROW WHEN ((OLD.status,OLD.country_id) IS DISTINCT FROM (NEW.status,NEW.country_id))
 EXECUTE FUNCTION v2_catalog_public_dependencies();
CREATE TRIGGER catalog_area_dependencies AFTER UPDATE OF status,governorate_id,name_en ON areas
 FOR EACH ROW WHEN ((OLD.status,OLD.governorate_id,OLD.name_en) IS DISTINCT FROM (NEW.status,NEW.governorate_id,NEW.name_en))
 EXECUTE FUNCTION v2_catalog_public_dependencies();
CREATE TRIGGER catalog_category_group_dependencies AFTER UPDATE OF is_active ON category_groups
 FOR EACH ROW WHEN (OLD.is_active IS DISTINCT FROM NEW.is_active) EXECUTE FUNCTION v2_catalog_public_dependencies();
CREATE TRIGGER catalog_category_dependencies AFTER UPDATE OF is_active,icon_key,map_pin_asset_key,category_group_id ON place_categories
 FOR EACH ROW WHEN ((OLD.is_active,OLD.icon_key,OLD.map_pin_asset_key,OLD.category_group_id)
   IS DISTINCT FROM (NEW.is_active,NEW.icon_key,NEW.map_pin_asset_key,NEW.category_group_id))
 EXECUTE FUNCTION v2_catalog_public_dependencies();
CREATE TRIGGER catalog_vibe_dependencies AFTER UPDATE OF is_active ON vibes
 FOR EACH ROW WHEN (OLD.is_active IS DISTINCT FROM NEW.is_active) EXECUTE FUNCTION v2_catalog_public_dependencies();
CREATE TRIGGER catalog_brand_dependencies AFTER UPDATE OF is_active,name ON brands
 FOR EACH ROW WHEN ((OLD.is_active,OLD.name) IS DISTINCT FROM (NEW.is_active,NEW.name))
 EXECUTE FUNCTION v2_catalog_public_dependencies();
CREATE TRIGGER catalog_brand_market_dependencies AFTER INSERT OR DELETE OR UPDATE OF is_active,brand_id,country_id ON brand_markets
 FOR EACH ROW EXECUTE FUNCTION v2_catalog_public_dependencies();

CREATE FUNCTION v2_catalog_suppression_dependencies() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE old_row place_suppressions; new_row place_suppressions;
BEGIN
 IF TG_OP<>'INSERT' THEN old_row:=OLD; END IF;
 IF TG_OP<>'DELETE' THEN new_row:=NEW; END IF;
 PERFORM v2_log_catalog_batch('place',ARRAY(
   SELECT DISTINCT affected.id::text FROM (
     SELECT old_row.place_id AS id WHERE old_row.is_active
     UNION ALL SELECT new_row.place_id WHERE new_row.is_active
     UNION ALL SELECT s.place_id FROM place_sources s
       WHERE (old_row.is_active AND (s.source_id,s.object_type,s.external_id)=(old_row.source_id,old_row.object_type,old_row.external_id))
          OR (new_row.is_active AND (s.source_id,s.object_type,s.external_id)=(new_row.source_id,new_row.object_type,new_row.external_id))
   ) affected JOIN places p ON p.id=affected.id
   WHERE p.publication_status='published' AND p.eligibility_status='eligible'
   ORDER BY affected.id::text));
 RETURN NULL;
END $$;
REVOKE ALL ON FUNCTION v2_catalog_suppression_dependencies() FROM PUBLIC;
CREATE TRIGGER catalog_suppression AFTER INSERT OR DELETE OR UPDATE OF is_active,place_id,source_id,object_type,external_id,country_id
 ON place_suppressions FOR EACH ROW EXECUTE FUNCTION v2_catalog_suppression_dependencies();

CREATE FUNCTION v2_catalog_source_suppression_dependencies() RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = pg_catalog, public, pg_temp AS $$
DECLARE old_id uuid; new_id uuid;
BEGIN
 IF TG_OP<>'INSERT' AND EXISTS(SELECT FROM place_suppressions x WHERE x.is_active
   AND (x.source_id,x.object_type,x.external_id)=(OLD.source_id,OLD.object_type,OLD.external_id))
 THEN old_id:=OLD.place_id; END IF;
 IF TG_OP<>'DELETE' AND EXISTS(SELECT FROM place_suppressions x WHERE x.is_active
   AND (x.source_id,x.object_type,x.external_id)=(NEW.source_id,NEW.object_type,NEW.external_id))
 THEN new_id:=NEW.place_id; END IF;
 PERFORM v2_log_catalog_batch('place',ARRAY(
   SELECT p.id::text FROM places p WHERE p.id IN (old_id,new_id)
     AND p.publication_status='published' AND p.eligibility_status='eligible' ORDER BY p.id));
 RETURN NULL;
END $$;
REVOKE ALL ON FUNCTION v2_catalog_source_suppression_dependencies() FROM PUBLIC;
CREATE TRIGGER catalog_source_suppression AFTER INSERT OR DELETE OR UPDATE OF source_id,object_type,external_id,place_id
 ON place_sources FOR EACH ROW EXECUTE FUNCTION v2_catalog_source_suppression_dependencies();

CREATE FUNCTION v2_catalog_media_dependencies() RETURNS trigger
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
 RETURN NULL;
END $$;
REVOKE ALL ON FUNCTION v2_catalog_media_dependencies() FROM PUBLIC;
CREATE TRIGGER catalog_media_asset AFTER UPDATE OF status,visibility,external_url ON media_assets
 FOR EACH ROW WHEN ((OLD.status,OLD.visibility,OLD.external_url) IS DISTINCT FROM (NEW.status,NEW.visibility,NEW.external_url))
 EXECUTE FUNCTION v2_catalog_media_dependencies();
CREATE TRIGGER catalog_media_rights AFTER INSERT OR DELETE OR UPDATE OF media_asset_id,rights_status,availability_status
 ON media_provenance FOR EACH ROW EXECUTE FUNCTION v2_catalog_media_dependencies();

-- An identical PostgreSQL NOTIFY is coalesced within the writing transaction.
CREATE FUNCTION v2_notify_catalog_change() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
 PERFORM pg_catalog.pg_notify('places_catalog_changed','changed');
 RETURN NULL;
END $$;
REVOKE ALL ON FUNCTION v2_notify_catalog_change() FROM PUBLIC;
CREATE TRIGGER catalog_change_notify AFTER INSERT ON catalog_changes
 FOR EACH STATEMENT EXECUTE FUNCTION v2_notify_catalog_change();
CREATE TRIGGER catalog_generation_notify AFTER UPDATE OF generation_id ON catalog_state
 FOR EACH ROW WHEN (OLD.generation_id IS DISTINCT FROM NEW.generation_id)
 EXECUTE FUNCTION v2_notify_catalog_change();

COMMIT;
