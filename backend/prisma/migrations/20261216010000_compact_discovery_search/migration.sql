CREATE EXTENSION IF NOT EXISTS pg_trgm;
CREATE FUNCTION catalog_fold(text) RETURNS text
LANGUAGE sql IMMUTABLE PARALLEL SAFE STRICT AS $$
  SELECT trim(regexp_replace(translate(lower($1),
    'أإآٱىئؤة٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹ءـًٌٍَُِّْٰ',
    'ااااييوه01234567890123456789'), '[^a-z0-9ء-ي]+', ' ', 'g'))
$$;
-- The C locale has no Arabic word characters. Encode the folded UTF-8 text
-- for candidate filtering and recheck on the original fold for byte alignment.
CREATE FUNCTION catalog_search_key(text) RETURNS text
LANGUAGE sql IMMUTABLE PARALLEL SAFE STRICT AS $$
  SELECT encode(convert_to(public.catalog_fold($1),'UTF8'),'hex')
$$;
CREATE INDEX places_search_key_trgm ON places USING gin (
  catalog_search_key(name || ' ' || coalesce(name_ar,'') || ' ' || coalesce(name_en,'')) gin_trgm_ops
);
