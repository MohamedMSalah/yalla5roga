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
SELECT to_regclass('review27.core') IS NULL AS fresh \gset
\if :fresh
-- Reviewed ADM2 labels. Restrict ambiguous or cross-parent names explicitly by ISO.
CREATE TABLE district_labels AS
SELECT 'EG-'||split_part(v,'|',1) region, split_part(v,'|',2) en, split_part(v,'|',3) ar
FROM unnest(string_to_array($codes$ALX|Muntazah|المنتزه
ALX|Al Amreia|العامرية
ALX|Burg al-Arab|برج العرب
ALX|Burg Al-Arab City|مدينة برج العرب
ASN|Adfu|إدفو
ASN|Aswan|أسوان
ASN|Nasr|نصر النوبة
AST|Assuit|أسيوط
AST|Al-Ghanayem|الغنايم
AST|Dayrut|ديروط
AST|Sidfa|صدفا
BA|Hurghada 1|أول الغردقة
BA|Hurghada 2|ثان الغردقة
BA|Qusir|القصير
BA|Ras Gharib|رأس غارب
BA|Safaga|سفاجا
BA|Shallatin|الشلاتين
BH|Abu-l-Matamir|أبو المطامير
BH|Damanhur|دمنهور
BH|Itay Al-Barud|إيتاي البارود
BH|Kum Hamada|كوم حمادة
BH|Rashid|رشيد
BH|Wadi Al-NatrUn|وادي النطرون
BH|Al-Mahmudiyya|المحمودية
BH|Al-Rahmaniyya|الرحمانية
BH|Badr|بدر
BNS|Bani Swayf|بني سويف
BNS|Al Wasta|الواسطى
BNS|Al Fashn|الفشن
BNS|Nasir|ناصر
C|Al Sahil|الساحل
C|Hilwan|حلوان
C|Shroq|الشروق
C|Al Tibbin|التبين
C|Zawiyya Al-Hamra|الزاوية الحمراء
DK|El Mansora|المنصورة
DK|Mit Ghamr|ميت غمر
DK|Dikirnis|دكرنس
DK|Aga|أجا
DK|Minya Al-Nasr|منية النصر
DK|Nebro|نبروه
DK|Shirbin|شربين
DK|Gamaliyya|الجمالية
DT|Kafr Sad|كفر سعد
DT|Dumyat|دمياط
FYM|Fayyum|الفيوم
GH|Kafr Al-Zayyat|كفر الزيات
GH|Qutur|قطور
GH|Tanta|طنطا
GH|El Mahalla El Kobra|المحلة الكبرى
GH|Samannud|سمنود
GH|Zifta|زفتى
GZ|DuqqI|الدقي
GZ|Al-Aguza|العجوزة
GZ|Giza|الجيزة
GZ|Imbaba|إمبابة
GZ|Waraq|الوراق
GZ|Badrashain|البدرشين
GZ|Atfeh|أطفيح
GZ|Auseem|أوسيم
GZ|Ayat|العياط
IS|Ismailiyya|الإسماعيلية
IS|Ismailiyya 1|أول الإسماعيلية
IS|Qantara Gharb, al-|القنطرة غرب
IS|Qantara Sharq, al-|القنطرة شرق
IS|Tal al-Kabir, al-|التل الكبير
JS|Sharm el-Sheikh|شرم الشيخ
JS|Nuweiba|نويبع
JS|Ras Sidr|رأس سدر
JS|Taba|طابا
KB|Al Khanka|الخانكة
KB|Shibin al-Qanatir|شبين القناطر
KB|Shubra Al-Khayma 2|ثان شبرا الخيمة
KB|Qanatir Al-Khayriyya|القناطر الخيرية
KB|Qalyub|قليوب
KB|Kafr Shukr|كفر شكر
KB|Tukh|طوخ
KFS|Biyalu|بيلا
KFS|Burullus|البرلس
KFS|Disuq|دسوق
KFS|Kafr Al-Shaykh|كفر الشيخ
KFS|Mitubas|مطوبس
KN|Qina|قنا
KN|Abu Tisht|أبو تشت
KN|Al Waqf|الوقف
KN|Dishna|دشنا
KN|Farshut|فرشوط
KN|Nag Hammadi|نجع حمادي
KN|Naqada|نقادة
KN|Qus|قوص
LX|Luxor|الأقصر
LX|Isna|إسنا
MN|Markz Al Idwa|مركز العدوة
MN|Markz Dir Mawas|مركز دير مواس
MNF|Al-Bagur|الباجور
MNF|Ashmun|أشمون
MNF|Birkat Al-Sab|بركة السبع
MNF|Minuf|منوف
MNF|Quwisna|قويسنا
MNF|Sadat City|مدينة السادات
MNF|Shibin al-Kum|شبين الكوم
MNF|Tala|تلا
MT|Al-Hammam|الحمام
MT|Daba|الضبعة
MT|Marsa Matruh|مرسى مطروح
MT|Salloum|السلوم
MT|Siwa|سيوة
PTS|Al-Ganoub|الجنوب
PTS|Al-Ganoub 2|ثان الجنوب
PTS|Al-Manasra|المناصرة
PTS|Al-Sharq|الشرق
PTS|Port Fuad|بورفؤاد
SHG|Al-Balyana|البلينا
SHG|Al-Maragha|المراغة
SHG|Al-Minshat|المنشأة
SHG|Dar al-Salam|دار السلام
SHG|Suhag|سوهاج
SHG|Tahta|طهطا
SHG|Tama|طما
SHR|Abu Hammad|أبو حماد
SHR|Al-Husayniya|الحسينية
SHR|Dyarb Nigm|ديرب نجم
SHR|El-Ibrahimiya|الإبراهيمية
SHR|Faqus|فاقوس
SHR|Kafr Saqr|كفر صقر
SHR|Mashtul Al-Suq|مشتول السوق
SHR|Minya al-Qamh|منيا القمح
SHR|Zaqaziq|الزقازيق
SIN|El Arish 1|أول العريش
SIN|Rafah|رفح
SIN|Rummana|رمانة
SIN|Nakhl|نخل
SUZ|Al-Ganayin|الجناين
SUZ|Ataqa|عتاقة
SUZ|Faysal|فيصل
SUZ|Suez|السويس
WAD|A-Dakhla Oasis|واحة الداخلة
WAD|Al Farafra Oasis|واحة الفرافرة
WAD|Al-Kharga Oasis|واحة الخارجة$codes$,E'\n')) v;
-- Conservative interiors only. Never infer an area from a name, buffer a venue,
-- or assign a point outside the original source. Keep whole originals in polygons.
CREATE TABLE footprints AS
WITH shapes AS (
 SELECT c.code AS region,c.en,c.ar,c.provider,c.locality,c.kind,c.ref,c.version,c.geom
 FROM covered c WHERE c.provider='osm' AND c.locality IN ('neighbourhood','village','town','city','suburb','quarter')
 AND c.en ~ '[A-Za-z]' AND c.ar ~ '[ء-ي]' AND length(c.en) BETWEEN 3 AND 150 AND length(c.ar)<=150
 UNION ALL
 SELECT l.region,l.en,l.ar,p.provider,p.locality,p.kind,p.ref,p.version,p.geom
 FROM district_labels l JOIN polygons p ON p.en=l.en AND p.provider='geoboundaries' WHERE ST_IsValid(p.geom)
), masks AS MATERIALIZED (
 SELECT s.*,g.id parent,ST_Intersection(ST_Intersection(s.geom,g.boundary),b.geom) AS mask
 FROM shapes s JOIN governorates g ON g.administrative_code=s.region AND g.status='verified'
 JOIN comparison b ON b.iso=s.region WHERE
 EXISTS(SELECT FROM work w WHERE w.outcome='geographic_uncertainty' AND w.region=s.region AND ST_Contains(s.geom,w.pt))
 AND NOT EXISTS(SELECT FROM area_sources a WHERE a.provider=s.provider AND a.object_type=s.kind AND a.external_id=s.ref)
 AND NOT EXISTS(SELECT FROM areas a WHERE a.governorate_id=g.id AND (a.normalized_name=lower(s.en) OR catalog_fold(a.name_ar)=catalog_fold(s.ar)))
)
SELECT *,st_area(mask)/nullif(st_area(geom),0) ratio FROM masks WHERE NOT ST_IsEmpty(mask);
CREATE INDEX ON footprints USING gist(mask);
-- Original OSM insertions must already be covered by the current parent.
-- Use reviewed district polygons in preference to smaller overlapping OSM features.
CREATE TABLE core AS SELECT *,NULL::uuid aid,NULL::geometry boundary FROM footprints WHERE false;
CREATE INDEX ON core USING gist(boundary);
DO $$
DECLARE s footprints%ROWTYPE; used geometry; shape geometry;
BEGIN
 FOR s IN SELECT * FROM footprints WHERE ratio>=.85
 ORDER BY (provider='geoboundaries') DESC, st_area(mask),ref,kind LOOP
   IF EXISTS(SELECT FROM core x WHERE x.parent=s.parent AND (lower(x.en)=lower(s.en) OR catalog_fold(x.ar)=catalog_fold(s.ar))) THEN CONTINUE; END IF;
   SELECT ST_UnaryUnion(ST_Collect(t.boundary)) INTO used FROM (
    SELECT a.boundary FROM areas a WHERE a.governorate_id=s.parent AND a.boundary && s.mask
    UNION ALL SELECT c.boundary FROM core c WHERE c.parent=s.parent AND c.boundary && s.mask) t;
   shape:=ST_Multi(ST_CollectionExtract(ST_Buffer(CASE WHEN used IS NULL THEN s.mask ELSE ST_Difference(s.mask,used) END,-0.00001),3));
   IF ST_IsEmpty(shape) OR NOT ST_IsValid(shape) OR NOT ST_Covers(s.geom,shape)
   OR NOT EXISTS(SELECT FROM work w WHERE w.region=s.region AND w.outcome='geographic_uncertainty' AND ST_Contains(shape,w.pt))
   OR NOT EXISTS(SELECT FROM governorates g JOIN comparison b ON g.administrative_code=b.iso WHERE g.id=s.parent AND ST_Covers(g.boundary,shape) AND ST_Covers(b.geom,shape))
   THEN CONTINUE; END IF;
   INSERT INTO core SELECT s.*,md5('review27:'||s.provider||':'||s.kind||':'||s.ref)::uuid,shape;
 END LOOP;
END $$;
CREATE UNIQUE INDEX ON core(aid);
ANALYZE core;
CREATE TABLE spatial AS
SELECT w.provider,w.id,w.occurrence,w.region,w.outcome,w.pt,
 CASE WHEN NOT ST_Contains(g.boundary,w.pt) OR NOT ST_Contains(b.geom,w.pt) OR b.iso IS NULL THEN 'parent_conflict'
 WHEN a.n>1 THEN 'multiple_areas'
 WHEN a.n=1 THEN 'existing_area'
 WHEN c.aid IS NULL THEN 'no_verified_area'
 WHEN ST_DWithin(ST_Boundary(c.boundary),w.pt,.00020) THEN 'edge'
 WHEN c.provider='geoboundaries' AND EXISTS(SELECT FROM polygons z WHERE z.provider='geoboundaries' AND z.ref<>c.ref AND ST_Contains(z.geom,w.pt)) THEN 'multiple_districts'
 WHEN c.provider='osm' AND EXISTS(SELECT FROM footprints f WHERE f.provider='osm' AND (f.kind,f.ref)<>(c.kind,c.ref) AND f.locality=c.locality AND ST_Contains(f.geom,w.pt) AND NOT ST_ContainsProperly(f.geom,c.geom)) THEN 'competing_osm'
 ELSE 'core' END geo,
 coalesce(a.aid,c.aid) aid
FROM work w LEFT JOIN governorates g ON g.administrative_code=w.region LEFT JOIN comparison b ON b.iso=w.region
LEFT JOIN LATERAL(SELECT count(*) n,(array_agg(id))[1] aid FROM areas a WHERE a.status='verified' AND a.governorate_id=g.id AND ST_Contains(a.boundary,w.pt)) a ON true
LEFT JOIN core c ON c.parent=g.id AND ST_Contains(c.boundary,w.pt)
WHERE w.verdict='review' OR w.outcome IN ('geographic_uncertainty','potential_duplication','branch_review');
ALTER TABLE spatial ADD PRIMARY KEY(provider,id,occurrence);
\endif
COMMIT;
