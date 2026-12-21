-- Optional operator-only read-only fingerprint collection on one chosen branch.
-- Save output privately. Compare the same column set at the same schema version.
-- The pre-migration export omitted the new nullable translation columns.
\set ON_ERROR_STOP on
BEGIN TRANSACTION ISOLATION LEVEL REPEATABLE READ READ ONLY;
SET LOCAL statement_timeout='90s';
SET LOCAL TIME ZONE 'UTC';
SET LOCAL search_path=public,pg_catalog;
select t.table_schema s,t.table_name t,string_agg(c.column_name,',' order by c.ordinal_position) cols, (select string_agg(k.column_name,',' order by k.ordinal_position) from information_schema.key_column_usage k join information_schema.table_constraints u using(table_schema,table_name,constraint_name) where u.constraint_type='PRIMARY KEY' and k.table_schema=t.table_schema and k.table_name=t.table_name) pk from information_schema.tables t join information_schema.columns c using(table_schema,table_name) where t.table_schema not in ('information_schema','pg_catalog','neon','neon_auth') and table_type='BASE TABLE' group by 1,2 order by 1,2;
SELECT migration_name,checksum,finished_at IS NOT NULL AND rolled_back_at IS NULL ok
 FROM public._prisma_migrations ORDER BY migration_name;
SELECT count(*) foreign_keys,count(*) FILTER(WHERE NOT convalidated) unvalidated
 FROM pg_constraint WHERE contype='f' AND connamespace='public'::regnamespace;
SELECT format(
 'SELECT %L AS relation,count(*) AS rows,md5(string_agg(md5(row(%s)::text),'''' ORDER BY %s)) key_hash,
 md5(string_agg(md5(to_jsonb(r)::text),'''' ORDER BY %s)) content_hash FROM public.%I r',
 t,pk,pk,pk,t)
FROM (
 SELECT k.table_name t,string_agg(quote_ident(k.column_name),',' ORDER BY k.ordinal_position) pk
 FROM information_schema.key_column_usage k JOIN information_schema.table_constraints c
 USING(table_schema,table_name,constraint_name)
 WHERE c.constraint_type='PRIMARY KEY' AND k.table_schema='public'
 GROUP BY k.table_name
) q ORDER BY t
\gexec
select count(*) canonical,count(v.id) visible,count(distinct p.id) distinct_ids,count(*) filter(where a.id is null or g.id is null or c.id is null or p.brand_id is not null and b.id is null) invalid_refs,count(*) filter(where p.location is null or not st_isvalid(p.location)) invalid_locations, (select count(*) from public._prisma_migrations where finished_at is null and rolled_back_at is null) failed_migrations,(select count(*) from pg_index where not indisvalid) invalid_indexes,(select count(*) from pg_constraint where connamespace='public'::regnamespace and contype='f' and not convalidated) unvalidated_fk,(select count(*) from pg_proc where proname='invalidate_place_copy') translation_function,(select count(*) from pg_trigger where tgname='invalidate_place_copy') translation_trigger from public.places p left join public.discoverable_places v using(id) left join public.areas a on a.id=p.area_id left join public.governorates g on g.id=a.governorate_id left join public.place_categories c on c.id=p.category_id left join public.brands b on b.id=p.brand_id;
COMMIT;
