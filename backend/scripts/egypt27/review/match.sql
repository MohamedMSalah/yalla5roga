\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database() <> 'yalla_test_egypt27_review' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port()<>15469 OR current_user<>'fixture' OR EXISTS(SELECT FROM public.users)
 THEN RAISE EXCEPTION 'Review fixture only'; END IF;
END $$;
SET LOCAL client_encoding='UTF8';
SET LOCAL search_path=review27,egypt27,public;
SELECT pg_advisory_xact_lock(270017);
SELECT to_regclass('review27.resolution') IS NULL AS fresh \gset
\if :fresh
-- Preserve candidate, canonical and previously suppressed identities separately.
CREATE TABLE entities AS
 SELECT 'p:'||b.id k,b.id place_id,b.visible,b.location pt,b.category_id category,b.area_id aid,
 b.brand_id,b.name,w.sid,catalog_fold(b.name) label,coalesce(w.names,'{}')||ARRAY[catalog_fold(b.name)] aliases,
 w.phone_hash,w.web_hash,catalog_fold(b.address) addr,catalog_fold(w.brand) brand,w.brand_qid,w.host,w.wikidata,w.phonetic,w.confidence,
 NULL::text provider,NULL::text id
 FROM baseline b LEFT JOIN assessed w ON w.original_place=b.id
 UNION ALL
 SELECT 'o:'||w.provider||':'||w.id,NULL,true,w.pt,w.category,w.aid,NULL,w.name,w.sid,w.label,w.names,
 w.phone_hash,w.web_hash,w.addr,catalog_fold(w.brand),w.brand_qid,w.host,w.wikidata,w.phonetic,w.confidence,w.provider,w.id
 FROM assessed w JOIN place_categories k ON k.id=w.category AND k.is_active
 WHERE w.original_place IS NULL AND w.decision='eligible' AND w.geo IN ('core','existing_area')
 AND (outcome IN ('geographic_uncertainty','potential_duplication') OR basis='typed_contact_address_web')
 AND w.label !~ '(صيان[هة]|محمول|ادوات مكتبي|مدرسيه|مولدات|مطابع|فوتوكوبي|للطباعه|stationery|طباعة|معمل|عياده|محطه|مستشفي|صيدليه|مسجد|مدرسه|(^| )(بار|كازينو|حانه|خماره|شيشه|خمور|فيب|bar|casino|pub|night club|nightclub|beer|hookah|shisha|vape|tobacco|wine|disco)( |$))'
 AND (w.basis<>'typed_contact_address_web' OR w.label ~ '(كتب|كتاب|book|comics|عصير|عصائر|عصاير|juice|smoothie|market|سوق)')
 AND NOT coalesce(w.tags ?| ARRAY['construction','abandoned','disused'],false)
 AND NOT EXISTS(SELECT FROM place_suppressions s WHERE s.is_active AND s.source_id=w.sid AND s.external_id=split_part(w.id,':',2) AND s.object_type=split_part(w.id,':',1))
 AND NOT EXISTS(SELECT FROM place_sources s WHERE s.source_id=w.sid AND s.external_id=split_part(w.id,':',2) AND s.object_type=split_part(w.id,':',1));
ALTER TABLE entities ADD PRIMARY KEY(k);
CREATE INDEX ON entities USING gist(pt);
CREATE INDEX ON entities(place_id);
ANALYZE entities;
-- Review all canonical pins and new observations symmetrically, without pruning by category first.
CREATE TABLE signals AS
WITH nearby AS (
 SELECT a.k l,b.k r,ST_Distance(a.pt::geography,b.pt::geography) meters,
 a.category=b.category compatible,a.aid=b.aid same_area,a.sid<>b.sid cross_source,
 a.aliases && b.aliases identical,similarity(a.label,b.label) sim,
 a.label ~ '[ء-ي]' AND b.label ~ '[ء-ي]' OR a.label ~ '[a-z]' AND b.label ~ '[a-z]' shared_script,
 coalesce(a.phone_hash=b.phone_hash,false) phone,coalesce(a.web_hash=b.web_hash,false) website,
 coalesce(a.addr=b.addr AND length(a.addr)>=12,false) street,
 coalesce(a.wikidata=b.wikidata OR ('item:'||a.wikidata)=b.id OR ('item:'||b.wikidata)=a.id,false) entity_id,
 coalesce(a.brand=b.brand OR a.brand_qid=b.brand_qid,false) brand,
 coalesce(a.brand<>b.brand AND a.brand IS NOT NULL AND b.brand IS NOT NULL,false) distinct_brand,
 coalesce(a.phonetic=b.phonetic AND length(a.phonetic)>=3,false) sounds_alike,
 least(length(a.label),length(b.label)) name_length,
 a.label LIKE b.label||' %' OR b.label LIKE a.label||' %' partial,
 a.phone_hash IS NOT NULL AND b.phone_hash IS NOT NULL AND a.phone_hash<>b.phone_hash different_phone
 FROM entities a JOIN entities b ON a.k<b.k AND a.pt && ST_Expand(b.pt,.0015)
 AND ST_DWithin(a.pt::geography,b.pt::geography,120)
 WHERE a.place_id IS NULL
)
SELECT *, CASE
 WHEN compatible AND same_area AND NOT distinct_brand AND NOT different_phone AND
  ((entity_id AND meters<=40 AND (identical OR sim>=.6)) OR
   (identical AND name_length>=4 AND meters<=20 AND (phone OR website AND street OR cross_source AND street AND meters<=8)))
 THEN 'strong'
 WHEN identical OR entity_id OR phone OR website AND meters<=40 OR brand OR sounds_alike
   OR sim>=.56 OR partial AND name_length>=5 OR compatible AND meters<5 AND NOT distinct_brand
   OR compatible AND NOT shared_script AND meters<=45 AND NOT (different_phone OR distinct_brand)
   OR compatible AND street AND sim>=.3
 THEN 'ambiguous'
 ELSE 'distinct' END link
FROM nearby;
CREATE INDEX ON signals(l);
CREATE INDEX ON signals(r);
ANALYZE signals;
CREATE TABLE edges AS
 SELECT l k,r other,link FROM signals WHERE link<>'distinct'
 UNION ALL SELECT r,l,link FROM signals WHERE link<>'distinct';
CREATE INDEX ON edges(k);
ANALYZE edges;
CREATE TABLE degree AS SELECT k,count(*) n,min(other) other,min(link) link FROM edges GROUP BY 1;
ALTER TABLE degree ADD PRIMARY KEY(k);
CREATE TABLE resolution AS
WITH resolved AS (
 SELECT a.k,a.provider,a.id,a.aid,a.category,d.other,
 CASE WHEN d.k IS NULL THEN 'distinct'
 WHEN d.n=1 AND d.link='strong' AND t.n=1 AND b.visible THEN
   CASE WHEN b.place_id IS NULL AND a.k<b.k THEN 'pair_primary' ELSE 'pair_secondary' END
 ELSE 'needs_identity_review' END action,
 b.place_id target
 FROM entities a LEFT JOIN degree d ON a.k=d.k LEFT JOIN entities b ON d.other=b.k LEFT JOIN degree t ON b.k=t.k
 WHERE a.place_id IS NULL
)
SELECT *,CASE WHEN action IN ('distinct','pair_primary') THEN md5('egypt27-v1:'||provider||':'||id)::uuid END new_place FROM resolved;
ALTER TABLE resolution ADD PRIMARY KEY(k);
UPDATE resolution r SET target=p.new_place FROM resolution p WHERE p.k=r.other AND r.action='pair_secondary' AND p.action='pair_primary';
DO $$ BEGIN IF EXISTS(SELECT FROM resolution WHERE action='pair_secondary' AND target IS NULL)
 OR EXISTS(SELECT FROM resolution r JOIN edges e ON e.k=r.k WHERE r.action='distinct')
 THEN RAISE EXCEPTION 'Unsafe identity resolution'; END IF; END $$;
\endif
COMMIT;
