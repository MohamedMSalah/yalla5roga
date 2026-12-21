ALTER TABLE places ADD COLUMN description_ar text, ADD COLUMN description_en text;

-- A venue that moves or changes identity must be reviewed again.
CREATE FUNCTION invalidate_place_copy() RETURNS trigger LANGUAGE plpgsql AS $$
BEGIN
  IF ROW(NEW.name,NEW.name_ar,NEW.name_en,NEW.category_id,NEW.area_id,NEW.description)
     IS DISTINCT FROM ROW(OLD.name,OLD.name_ar,OLD.name_en,OLD.category_id,OLD.area_id,OLD.description)
     AND ROW(NEW.description_ar,NEW.description_en) IS NOT DISTINCT FROM ROW(OLD.description_ar,OLD.description_en)
  THEN
    IF OLD.description IN (OLD.description_ar,OLD.description_en) AND NEW.description=OLD.description THEN
      NEW.description := NULL;
    END IF;
    NEW.description_ar := NULL;
    NEW.description_en := NULL;
  END IF;
  RETURN NEW;
END $$;
CREATE TRIGGER invalidate_place_copy BEFORE UPDATE ON places
FOR EACH ROW EXECUTE FUNCTION invalidate_place_copy();
