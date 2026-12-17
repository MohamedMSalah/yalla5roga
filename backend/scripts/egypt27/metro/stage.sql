\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database()<>'yalla_test_egypt27_metro' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port()<>15469 OR current_user<>'fixture' OR EXISTS(SELECT FROM public.users)
 THEN RAISE EXCEPTION 'Empty local metro fixture only'; END IF;
END $$;
SELECT pg_advisory_xact_lock(270018);
SET LOCAL search_path=metro,review27,egypt27,public;
SELECT to_regclass('metro.pending') IS NULL AS fresh \gset
\if :fresh
CREATE SCHEMA metro;
REVOKE ALL ON SCHEMA metro FROM PUBLIC;
CREATE TABLE metro.wikidata(qid text, kind text, category text, en text, ar text, lon double precision, lat double precision);
\copy metro.wikidata FROM '.places-data/egypt27/metro/facts.csv' CSV
CREATE TABLE metro.nsi(ref text,kind text,qid text,label text,ar text,en text);
\copy metro.nsi FROM '.places-data/egypt27/metro/brands.csv' CSV
CREATE TABLE metro.prior AS SELECT p.id,p.brand_id,v.id IS NOT NULL visible FROM places p LEFT JOIN discoverable_places v USING(id);
CREATE TABLE metro.facts AS
WITH source AS (SELECT w.*,ST_SetSRID(ST_Point(lon,lat),4326) pt,count(*) over(partition by qid) claims FROM metro.wikidata w)
SELECT w.*,g.administrative_code region,area.aid,area.n,
 EXISTS(SELECT FROM assessed a WHERE a.provider='wikidata' AND a.id='item:'||w.qid) prior_claim,
 EXISTS(SELECT FROM place_sources s WHERE s.source_id='wikidata' AND s.external_id=w.qid) linked
FROM source w JOIN governorates g ON ST_Contains(g.boundary,w.pt)
JOIN comparison c ON c.iso=g.administrative_code AND ST_Contains(c.geom,w.pt)
CROSS JOIN LATERAL (SELECT count(*) n, min(a.id::text)::uuid aid FROM areas a WHERE a.governorate_id=g.id
 AND a.status='verified' AND ST_Contains(a.boundary,w.pt) AND NOT ST_DWithin(ST_Boundary(a.boundary),w.pt,.00020)) area
WHERE g.administrative_code IN ('EG-C','EG-GZ','EG-ALX');
CREATE TABLE metro.pending AS SELECT a.*,f.final_disposition,
 CASE WHEN f.final_disposition='no_supported_category' AND (token IS NULL OR token='shopping')
 AND a.original_place IS NULL AND a.label ~ '(^| )(للمحاماه|للاستشارات القانونيه|للاستثمار العقاري|للتسويق العقاري|للتطوير العقاري|للمستلزمات الطبيه|لتاجير السيارات|للالوميتال|للسيراميك|للاطارات|للالات|للادوات الصحيه|للادويه|لاداره المشروعات|للشحن|للقطع الغيار|لقطع غيار|للتخليص الجمركي|للنقل البري|لخدمات المحمول|للتوريدات العموميه|للادوات الكهربائيه|للتكييف|للمنظفات|مكتب محاسب|مكتب استشاري|مركز صيانه|معمل تحاليل|مركز طبي|محطه بنزين|مغسله سيارات|عيادات|عياده|مكتب هندسي|محاسب قانوني|مدرسه|مخزن|مغسله ملابس|car repair|auto parts|car rental|engineering consultants|construction company|medical equipment|medical supplies|medical clinic|medical centre|medical laboratory|lawyer|legal services|real estate|car wash|car service|insurance agency|auto service|plumbing|shipping company|healthcare|dental|orthodontics|physiotherapy|pharmaceuticals|opticians|veterinary clinic|dermatology|pediatrician|dry cleaning)( |$)'
 AND a.label !~ '(مطعم|مول|كافيه|سينما|متحف|العاب|رياضي|فن |mall|cafe|restaurant|theat|park|garden|museum|shoppi|arcade|cinema|sport|gallery|studio|art |club|gym|market)'
 THEN 'nonvenue_service' ELSE 'review' END status2
FROM assessed a JOIN final_review f USING(provider,id,occurrence) WHERE f.final_state='review';
CREATE INDEX ON metro.pending USING gist(pt);
CREATE INDEX ON metro.pending(provider,id);
CREATE TABLE metro.branch_checks AS SELECT p.id,p.brand_id,b.name,b.identity_key,f.finding,
 coalesce(a.brand_qid,r.brand_qid) source_qid, coalesce(a.host,r.host) host,
 EXISTS(SELECT FROM metro.nsi n WHERE 'wikidata:'||n.qid=b.identity_key) indexed,
 EXISTS(SELECT FROM metro.nsi n WHERE 'wikidata:'||n.qid=b.identity_key AND n.qid=coalesce(a.brand_qid,r.brand_qid)) corroborated
 FROM places p JOIN brands b ON b.id=p.brand_id LEFT JOIN branch_findings f ON f.id=p.id
 LEFT JOIN anchor a ON a.id=p.id LEFT JOIN released r ON r.new_place=p.id;
DO $$ BEGIN IF (SELECT count(*) FROM metro.pending)<>64930 OR (SELECT count(*) FROM metro.prior)<>26853
 OR (SELECT count(*) FROM metro.branch_checks)<>933 OR (SELECT count(*) FROM metro.nsi)<>1420 OR (SELECT count(*) FROM metro.wikidata)<>209
 THEN RAISE EXCEPTION 'Input mismatch'; END IF; END $$;
\endif
COMMIT;
