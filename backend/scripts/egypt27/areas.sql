\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database() <> 'yalla_test_egypt27_final' OR host(inet_server_addr()) IS DISTINCT FROM '127.0.0.1'
 OR inet_server_port() <> 15469 OR current_user <> 'fixture' THEN RAISE EXCEPTION 'wrong fixture'; END IF;
END $$;
SET LOCAL client_encoding='UTF8';
SET LOCAL search_path=egypt27,public;
SELECT pg_advisory_xact_lock(271216);
SELECT to_regclass('egypt27.comparison') IS NULL AS assign_areas \gset
\if :assign_areas
CREATE TEMP TABLE adm1_raw(iso text,geo text);
\copy adm1_raw FROM '.places-data/egypt27/adm1.csv' CSV
CREATE TABLE IF NOT EXISTS comparison AS SELECT iso,ST_GeomFromGeoJSON(geo) geom FROM adm1_raw;
DO $$ BEGIN IF (SELECT count(distinct iso) FROM comparison WHERE ST_IsValid(geom))<>27 THEN RAISE EXCEPTION 'ADM1'; END IF; END $$;
CREATE TEMP TABLE labels AS SELECT split_part(label,'=',1) en,split_part(label,'=',2) ar FROM unnest(string_to_array($labels$Abu Simbel=أبو سمبل
Aswan City=مدينة أسوان
Daraw=دراو
Kum Umbu=كوم أمبو
Abnub=أبنوب
Abu Tig=أبو تيج
Al-Qusia=القوصية
Alfath=الفتح
Assuit City=مدينة أسيوط
Kesm Awal Assuit=قسم أول أسيوط
Kesm Than Assuit=قسم ثان أسيوط
Manfalut=منفلوط
Sahil Silim=ساحل سليم
Marsa Alam=مرسى علم
Abu Hummus=أبو حمص
Al-Dilingat=الدلنجات
Hush Isa=حوش عيسى
Idku=إدكو
Kafr Al-Dawwar=كفر الدوار
Ahnasya=إهناسيا
Bani Swayf City=مدينة بني سويف
Biba=ببا
Sumusta=سمسطا
Bany Abeed=بني عبيد
E Mansora 2=ثان المنصورة
El Mansora 1=أول المنصورة
Gamsa=جمصة
Mahalet Demna=محلة دمنة
Manzala=المنزلة
Matariyya=المطرية
Sinbillawin=السنبلاوين
Talkha=طلخا
Tamy Al-Amdid=تمي الأمديد
Dumyat 1=أول دمياط
Dumyat 2=ثان دمياط
Dumyat Al-Gadida=دمياط الجديدة
Fariskur=فارسكور
Ras al-Bar=رأس البر
Abshaway=أبشواي
Atsa=إطسا
Fayyum=الفيوم
Sinuras=سنورس
Tamya=طامية
Yousef El sadeq=يوسف الصديق
El Mahalla El Kobra 1=أول المحلة الكبرى
El Mahalla El Kobra 2=ثان المحلة الكبرى
Santa=السنطة
Tanta 1=أول طنطا
Tanta 2=ثان طنطا
Fayid=فايد
Ismailiyya 1=أول الإسماعيلية
Ismailiyya 2=ثان الإسماعيلية
Ismailiyya 3=ثالث الإسماعيلية
Abu Radis=أبو رديس
Al-Tur=الطور
Dahab=دهب
Sant Katrin=سانت كاترين
Abour=العبور
Banha=بنها
Khsos=الخصوص
Qaha=قها
Shubra Al-Khayma 1=أول شبرا الخيمة
Al Hamul=الحامول
Fuwwa=فوه
Kafr Al-Shaykh=كفر الشيخ
Qillin=قلين
Riyad=الرياض
Sidi Salim=سيدي سالم
Qift=قفط
Qina City=مدينة قنا
Armant=أرمنت
Isna=إسنا
Luxor=الأقصر
Kesm Al-minya=قسم المنيا
Kesm Mallawi=قسم ملوي
Markz Abu Qurqas=مركز أبو قرقاص
Markz Al Minya=مركز المنيا
Markz Bani Mazar=مركز بني مزار
Markz Maghagha=مركز مغاغة
Markz Mallawi=مركز ملوي
Markz Matay=مركز مطاي
Markz Samalut=مركز سمالوط
New Minya=المنيا الجديدة
Al-Shuhada=الشهداء
Minuf City=مدينة منوف
Sirs Al-Layyana City=مدينة سرس الليان
Alamn=العلمين
Sidi Barani=سيدي براني
Al-Arab=العرب
Al-Dawahy=الضواحي
Al-Munakh=المناخ
Al-Sharq=الشرق
Al-Zohour=الزهور
Port Fuad 2=ثان بورفؤاد
Akhmim City=مدينة أخميم
Girga=جرجا
Kawther=الكوثر
Kesm Tahta=قسم طهطا
Saqulta=ساقلته
Suhag-2=ثان سوهاج
Abu Kabir=أبو كبير
Al-Qanayat=القنايات
Al-Salhiyya=الصالحية
Bilbis=بلبيس
Hihya=ههيا
Qurin=القرين
Zaqaziq 1=أول الزقازيق
Zaqaziq 2=ثان الزقازيق
Al-Hasna=الحسنة
Bir Al-Abd=بئر العبد
El Arish 1=أول العريش
El Arish 2=ثان العريش
El Arish 3=ثالث العريش
El Arish 4=رابع العريش
Shaykh Zuwayd=الشيخ زويد
Al-Arbiin=الأربعين
Suez=السويس$labels$,E'\n')) label;
CREATE TEMP TABLE candidates ON COMMIT DROP AS
SELECT c.*,coalesce(c.ar,l.ar) arabic,lower(trim(c.en)) norm,md5('area:'||provider||':'||kind||':'||ref)::uuid aid
 FROM covered c JOIN comparison b ON c.code=b.iso LEFT JOIN labels l ON l.en=c.en AND c.provider='geoboundaries'
 WHERE length(coalesce(c.ar,l.ar)) BETWEEN 2 AND 150 AND length(c.en) BETWEEN 2 AND 150
 AND locality IN ('district','city','town','neighbourhood','village','hamlet','suburb','quarter')
 AND (ST_Covers(b.geom,c.geom) OR (c.provider='geoboundaries' AND ST_Area(ST_Intersection(b.geom,c.geom)::geography) >= .95*ST_Area(c.geom::geography)))
 AND NOT EXISTS (SELECT FROM area_sources s WHERE s.provider=c.provider AND s.external_id=c.ref AND s.object_type=c.kind);
CREATE INDEX ON candidates USING gist(geom);
ANALYZE candidates;
-- Prefer a fully contained district. Reject partial overlaps, equal polygons and ambiguous names.
CREATE TEMP TABLE chosen AS
SELECT c.* FROM candidates c WHERE NOT EXISTS (
 SELECT FROM areas a WHERE a.governorate_id=c.parent AND (a.normalized_name=c.norm OR
 (a.boundary && c.geom AND ST_Intersects(a.boundary,c.geom) AND NOT ST_Touches(a.boundary,c.geom))))
 AND NOT EXISTS (SELECT FROM candidates p WHERE p.parent=c.parent AND p.aid<>c.aid
 AND ((p.norm=c.norm AND (p.locality='district' OR c.locality<>'district')) OR
 (p.geom && c.geom AND ST_Intersects(p.geom,c.geom) AND NOT ST_Touches(p.geom,c.geom) AND
 (p.locality='district' OR (c.locality<>'district' AND NOT ST_ContainsProperly(c.geom,p.geom))))));
INSERT INTO areas(id,governorate_id,name_ar,name_en,normalized_name,area_type,boundary,center_longitude,center_latitude,status)
SELECT aid,parent,arabic,en,norm,(CASE WHEN locality='district' THEN 'district' WHEN locality IN ('city','town','village','hamlet') THEN 'settlement' ELSE 'neighborhood' END)::areas_area_type,geom,ST_X(ST_PointOnSurface(geom)),ST_Y(ST_PointOnSurface(geom)),'verified' FROM chosen;
INSERT INTO area_sources(area_id,provider,object_type,external_id,source_version,license,attribution,evidence,last_synced_at)
SELECT aid,provider,kind,ref,version,CASE WHEN provider='osm' THEN 'ODbL-1.0' ELSE 'CC-BY-3.0-IGO' END,
CASE WHEN provider='osm' THEN '© OpenStreetMap contributors' ELSE 'CAPMAS; OCHA ROMENA/HDX; geoBoundaries' END,
jsonb_build_object('method','current ADM1 containment, historical ADM1 corroboration','locality',locality,'arabic_translation',provider='geoboundaries'),now() FROM chosen;
\endif
COMMIT;
