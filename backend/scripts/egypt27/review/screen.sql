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
SELECT to_regclass('review27.selection') IS NULL AS fresh \gset
\if :fresh
-- Guard against e.g. a chain + locality suffix, a second script or a label shortened to one word.
CREATE TABLE tokens AS
 SELECT e.k,array_agg(DISTINCT word) words FROM entities e CROSS JOIN LATERAL
 unnest(string_to_array(array_to_string(e.aliases,' '),' ')) word
 WHERE length(word)>=4 AND word NOT IN ('مطعم','مطاعم','كافيه','مقهي','بيتزا','متحف','حديقه','محل','فندق','عصير','نادي','مركز','restaurant','restaurants','cafe','coffee','shop','shops','egypt','city','pizza','burgers','burger','chicken','museum','park','hotel','club','gymnastics','mall','center','food','house')
 GROUP BY e.k;
ALTER TABLE tokens ADD PRIMARY KEY(k);
CREATE TABLE cautions AS
 SELECT l,r,CASE
 WHEN s.compatible AND meters<=15 THEN 'close_same_type'
 WHEN s.compatible AND NOT shared_script AND meters<=65 THEN 'cross_script'
 ELSE 'shared_name_component' END reason
 FROM signals s LEFT JOIN tokens a ON a.k=s.l LEFT JOIN tokens b ON b.k=s.r
 WHERE s.link='distinct' AND NOT s.distinct_brand
 AND ((s.compatible AND (meters<=15 OR NOT shared_script AND meters<=65))
 OR a.words && b.words AND (s.compatible OR meters<=35));
CREATE INDEX ON cautions(l);
CREATE INDEX ON cautions(r);
CREATE TABLE precheck AS SELECT r.*,
 CASE
 WHEN r.action='needs_identity_review' THEN 'identity'
 WHEN w.provider='wikidata' AND r.action='distinct' THEN 'status'
 WHEN w.label ~ '(مقر اداري|مكتب ادار|تجهيزات|factory outlet|real estate|administrative office|عمارات|خدمه توصيل|delivery only|للتوريدات|للمقاولات)' THEN 'type'
 WHEN EXISTS (SELECT FROM cautions c WHERE c.l=r.k OR c.r=r.k) THEN 'identity'
 WHEN w.category IN ('historical_attractions','tourist_attractions','beaches','parks','shopping_malls','sports_centers') AND w.provider='overture' AND
 (w.name ~* '(street |medical|clinic|منزل|مدينه |قريه |عماره |شارع |حي |العقاري|كمبوند|منطقة |منطقه |residence|village|apartment)' OR
 w.token='historic_site' AND w.confidence<.7) THEN 'type'
 ELSE 'passed' END result
 FROM resolution r JOIN assessed w USING(provider,id);
CREATE UNIQUE INDEX ON precheck(k);
CREATE TABLE selection AS
 SELECT p.*,CASE WHEN p.result<>'passed' THEN p.result WHEN p.action LIKE 'pair_%' AND NOT EXISTS(
 SELECT FROM precheck q WHERE q.k=p.other AND q.result='passed') AND NOT EXISTS(
 SELECT FROM entities e WHERE e.k=p.other AND e.place_id IS NOT NULL AND e.visible) THEN 'peer_hold'
 ELSE 'passed' END clearance FROM precheck p;
CREATE UNIQUE INDEX ON selection(k);
CREATE UNIQUE INDEX ON selection(new_place);
CREATE TABLE approved AS SELECT a.*,s.new_place,s.target,s.action FROM assessed a JOIN selection s USING(provider,id)
 WHERE s.clearance='passed';
ALTER TABLE approved ADD PRIMARY KEY(provider,id);
-- Cross-source investigation also covers untitled category and low-confidence queues.
-- A single supplied label or contact is not enough to create a venue.
CREATE TABLE supporting AS
 SELECT w.provider,w.id,w.occurrence,e.k,e.place_id,
   ST_Distance(w.pt::geography,e.pt::geography) meters,w.names && e.aliases same_name,
   w.phone_hash=e.phone_hash phone,w.web_hash=e.web_hash website,
   w.wikidata=e.wikidata OR ('item:'||e.wikidata)=w.id entity_id,w.category=e.category same_category
 FROM assessed w JOIN entities e ON w.pt && ST_Expand(e.pt,.0008)
 AND ST_DWithin(w.pt::geography,e.pt::geography,65) AND w.sid<>e.sid
 AND (w.names && e.aliases OR w.phone_hash=e.phone_hash OR w.web_hash=e.web_hash OR w.wikidata=e.wikidata OR ('item:'||e.wikidata)=w.id)
 WHERE w.decision='review' AND w.original_place IS NULL AND e.visible;
CREATE INDEX ON supporting(provider,id,occurrence);
CREATE TABLE verified_sources AS
 SELECT w.*,NULL::uuid new_place,s.place_id target,'corroborated'::text action
 FROM supporting s JOIN assessed w USING(provider,id,occurrence) JOIN baseline p ON p.id=s.place_id
 WHERE s.same_name AND s.same_category AND s.meters<=20 AND (s.phone OR s.entity_id OR s.website AND s.meters<=8)
 AND w.geo='existing_area' AND w.aid=p.area_id AND w.basis IN ('low_source_confidence','evidence_missing')
 AND w.category IS NOT NULL AND w.outcome<>'ambiguous_type' AND w.reason<>'mixed_or_ambiguous'
 AND NOT EXISTS(SELECT FROM supporting t WHERE (t.provider,t.id)=(s.provider,s.id) AND t.k<>s.k)
 AND NOT EXISTS(SELECT FROM place_suppressions t WHERE t.is_active AND t.source_id=w.sid AND t.external_id=split_part(w.id,':',2) AND t.object_type=split_part(w.id,':',1));
INSERT INTO approved SELECT * FROM verified_sources;
DO $$ BEGIN
 IF EXISTS(SELECT FROM approved a WHERE a.new_place IS NULL AND NOT EXISTS(SELECT FROM baseline p WHERE p.id=a.target AND p.visible) AND NOT EXISTS(SELECT FROM approved b WHERE a.target=b.new_place))
 THEN RAISE EXCEPTION 'Missing canonical match'; END IF;
END $$;
\endif
COMMIT;
