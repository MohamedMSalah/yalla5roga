\set ON_ERROR_STOP on
BEGIN READ ONLY;
SET LOCAL search_path=audit27,public;
DO $$ BEGIN
 IF current_database() NOT IN ('yalla_test_egypt27_audit','yalla_test_egypt27_audit_final_restore')
 OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1' OR current_user<>'fixture' OR inet_server_port()<>15469
 OR EXISTS(SELECT FROM users) OR (SELECT count(*) FROM _prisma_migrations WHERE finished_at IS NOT NULL AND rolled_back_at IS NULL)<>27
 OR EXISTS(SELECT FROM prior x LEFT JOIN places p USING(id) WHERE p.id IS NULL OR x.name<>p.name OR x.category_id<>p.category_id
   OR x.brand_id IS DISTINCT FROM p.brand_id OR x.area_id<>p.area_id OR x.description IS NOT NULL AND x.description IS DISTINCT FROM p.description)
 OR EXISTS(SELECT FROM members x JOIN places p ON x.parent=p.id WHERE p.category_id<>'shopping_malls' OR x.parent=x.child)
 OR EXISTS(SELECT FROM recovered r JOIN areas a ON a.id=r.aid JOIN governorates g ON a.governorate_id=g.id WHERE NOT ST_Contains(a.boundary,r.pt) OR NOT ST_Contains(g.boundary,r.pt) OR g.administrative_code<>r.region)
 OR EXISTS(SELECT FROM redirects r JOIN discoverable_places p USING(id))
 OR (SELECT count(*) FROM place_sources s JOIN recovered r ON s.place_id=r.pid)<>29
 THEN RAISE EXCEPTION 'Unexpected changes or restore mismatch'; END IF;
END $$;
SELECT json_build_object('canonical',count(*),'visible',count(v.id),'brands',(select count(*) from brands),'branches',count(p.brand_id),'areas',(select count(*) from areas),
 'descriptions',count(p.description),'arabic',count(p.description_ar),'english',count(p.description_en),'bilingual',count(*) filter(where p.description_ar is not null and p.description_en is not null),
 'drafts',(select count(*) from cities.profiles),'unchangedDraftPairs',(select count(*) from cities.profiles f join places p using(id) where f.description_ar=p.description_ar and f.description_en=p.description_en),
 'priorDescriptionCount',(select count(description) from prior),'legacyPending',(select count(*) from (select l.* from ledger l where queue='review' and not exists(select from cities.decisions d where d.source_key=l.ref and d.status not in ('requires_verification','insufficient_evidence')) and not exists(select from resolved r where r.ref=l.ref)) q),
 'priorRaw',(select count(*) from ledger),'priorUnique',(select count(*) from ledger where first_seen=1),
 'totalSources',(select count(*) from place_sources),
 'catalogueDigest',md5(string_agg(md5(row(p.id,p.area_id,p.category_id,p.brand_id,p.name,p.latitude,p.longitude,p.description,p.description_ar,p.description_en,v.id)::text),'' order by p.id)),
 'sourcesDigest',(select md5(string_agg(md5(row(source_id,object_type,external_id,place_id)::text),'' order by source_id,object_type,external_id)) from place_sources))
 FROM places p LEFT JOIN discoverable_places v USING(id);
COMMIT;
