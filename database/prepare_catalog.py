"""Build a psql import from pinned public provider files. Requires Shapely 2."""
import argparse
import csv
import hashlib
import json
import re
import unicodedata
from collections import Counter, defaultdict
from pathlib import Path
from uuid import uuid5, NAMESPACE_URL

from shapely.geometry import Point, mapping, shape

HERE = Path(__file__).resolve().parent
REGIONS = {"EG-C", "EG-GZ", "EG-ALX"}
DIGESTS = {
    "egypt-boundaries.json": "0f31a29022259d96b16483b6682cfc448655240021f898202086ae0c109a4893",
    "egypt-areas-verified.json": "30781cef8b8f24a3f1813fb34fb115d18b92cdf28c2b09c7d3973b172c49d90b",
    "catalog-wikidata-brands.json": "aa18c54c59e6fa27d78d5cd8982d53b02d2ab6c5e0957a2d1fe9568ed56e9a37",
    "osm-all.ndjson": "0861efd8d54172f4f5bc63121282b53872882d07382e3712b7d83c7658b7e8de",
    "overture-all.ndjson": "b2ec5151789ceffe6b97a5f81533864ff058c76c7c109784e9a762130fc67194",
}
# Arabic display translations of the provider's identified districts. Geometry
# and identity always come from the verified source feature.
AR = dict(pair.split("|") for pair in """Abdin|عابدين
Imbaba|إمبابة
Al Khalifa|الخليفة
Auseem|أوسيم
Muharam Bik|محرم بك
Hilwan|حلوان
Tura|طرة
Hadaiq Al-Qubba|حدائق القبة
Nuzha|النزهة
Al Sharabiyya|الشرابية
Saf|الصف
Al Attarin|العطارين
A L Labban|اللبان
Al Zahir|الظاهر
Bulaq|بولاق
Shubra|شبرا
Umraniyya|العمرانية
Hwamdeia|الحوامدية
Bulaq Al-DakrUr|بولاق الدكرور
Misr Al-Qadima|مصر القديمة
Gamaliyya|الجمالية
Bab Al-Shariyya|باب الشعرية
Port Alexandria Police Department|قسم شرطة ميناء الإسكندرية
Sayyida Zainab|السيدة زينب
Badrashain|البدرشين
Al Wayli|الوايلي
Al Manshiyya|المنشية
Bab Sharqi|باب شرقي
Qasr Al-Nile|قصر النيل
15 Mayu|15 مايو
Al Gumruk|الجمرك
Madinat Nasr-2|مدينة نصر ثان
Karmuz|كرموز
Mina Al-Basal|مينا البصل
Kesm than Al Raml|قسم ثان الرمل
Minshat Nasir|منشأة ناصر
Al Zaytun|الزيتون
Al Azbakiyya|الأزبكية
Nasr City|مدينة نصر
Ain Shams|عين شمس
Al Darb al-Ahmar|الدرب الأحمر
Misr al-Gadida|مصر الجديدة
Zamalik|الزمالك
Kardasa|كرداسة
Sidi Gabir|سيدي جابر
Waraq|الوراق
Al Dikhila|الدخيلة
Muski|الموسكي
Muntazah|المنتزه
Maadi|المعادي
Basatin|البساتين
Rud Al-Farag|روض الفرج
Al-Ahram|الأهرام
Bahariya Oasis|الواحات البحرية
Badr|بدر
Al Raml|الرمل""".splitlines())
CATEGORIES = json.loads((HERE / "overture-categories.json").read_text())
OSM = {"amenity": {"restaurant":"restaurants","fast_food":"fast_food","cafe":"cafes","ice_cream":"ice_cream","cinema":"cinemas","theatre":"theaters","arts_centre":"cultural_centers","marketplace":"markets"},
       "leisure":{"park":"parks","garden":"gardens","bowling_alley":"bowling","swimming_pool":"swimming_pools","sports_centre":"sports_centers","fitness_centre":"sports_centers","water_park":"water_parks","amusement_arcade":"arcades","ice_rink":"ice_skating","escape_game":"escape_rooms","gaming_centre":"gaming_centers","indoor_play":"kids_entertainment","trampoline_park":"trampoline_parks"},
       "shop":{"bakery":"bakeries","coffee":"coffee_shops","mall":"shopping_malls","confectionery":"dessert_shops","pastry":"dessert_shops","ice_cream":"ice_cream"},
       "tourism":{"museum":"museums","gallery":"art_galleries","theme_park":"amusement_parks","zoo":"zoos","picnic_site":"picnic_areas","viewpoint":"outdoor_attractions","attraction":"tourist_attractions"},
       "historic":dict.fromkeys(("castle","archaeological_site","monument","memorial","ruins","fort"),"historical_attractions")}
PROHIBITED=set("bar pub nightclub night_club disco casino gambling gambling_venue liquor_store alcohol_store wine_shop alcohol liquor wine".split())
HOLDS=set("9c8f8240-67cb-4c1b-bdd5-9ace7de0109f 784fee98-50f9-4b6e-b4e3-31f71c558189 7fe4aee7-91ab-41c1-a6ec-dc40ea9b83f0 4ad1a6d6-1b45-4721-bb97-95ce38e28562 9180360a-8973-4f85-8862-5472a667518a 943fd8e2-c695-474f-a851-35970597d4e4 1245913a-4f14-4e8d-a125-c48599602194 37716894 4c5784dc-c825-4c89-8666-2cd4b4f466c5 ccbb71d7-ebeb-4252-95a4-e7b4038aa483 1112451649 1112451650".split())

def doc(path):
    return json.loads(path.read_bytes())

def checked(path):
    with path.open("rb") as stream:
        if hashlib.file_digest(stream,"sha256").hexdigest()!=DIGESTS[path.name]:
            raise ValueError(f"Unreviewed source version: {path.name}")
    return path

def normalized(text):
    return " ".join(re.findall(r"[^\W_]+",unicodedata.normalize("NFKC",text or "").casefold()))

def key(*parts):
    return str(uuid5(NAMESPACE_URL,"https://yalla5roga.local/v2/"+"/".join(parts)))

def copy_rows(out,table,rows):
    out.write(f"CREATE TEMP TABLE {table} (j jsonb) ON COMMIT DROP;\nCOPY {table} FROM STDIN WITH (FORMAT csv);\n")
    writer=csv.writer(out,lineterminator="\n")
    for row in rows:
        writer.writerow([json.dumps(row,ensure_ascii=False,separators=(",",":"))])
    out.write("\\.\n")

def geography(folder):
    govs=[]; areas=[]; shapes=defaultdict(list); excluded=Counter()
    for g in doc(checked(folder/"egypt-boundaries.json"))["entities"]:
        region=g.get("iso3166_2")
        if region not in REGIONS: continue
        names=dict(g["localized_names"])
        original=names["en"]
        names["en"]={"EG-GZ":"Giza","EG-C":"Cairo","EG-ALX":"Alexandria"}[region]
        govs.append(dict(region=region,id=key("governorate",region),names=names,source_name=original,geometry=g["geometry"],external=g["external_id"],version=g["version"]))
    parents={g["region"]:shape(g["geometry"]) for g in govs}
    assert parents.keys()==REGIONS
    bundle=doc(checked(folder/"egypt-areas-verified.json"))
    for a in bundle["areas"]:
        region=a["governorate"]
        if region not in REGIONS: continue
        en=a["names"]["en"]; ar=a["names"].get("ar") or AR.get(en)
        if a["parent"] or not ar:
            excluded["component_or_unverified_name"]+=1; continue
        polygon=shape(a["geometry"])
        if not polygon.is_valid or not parents[region].covers(polygon):
            excluded["boundary_conflict"]+=1; continue
        area_id=key("area",a["id"])
        areas.append(dict(id=area_id,governorate=key("governorate",region),en=en,ar=ar,
                          kind="locality" if a["kind"]=="municipality" else "district",external=a["id"],
                          components=a["components"],geometry=mapping(polygon),aliases=a["aliases"]))
        shapes[region].append((area_id,polygon))
    return govs,areas,shapes,excluded

def observe(source,r):
    t=r.get("tags",{}); typ=r.get("type","place"); rid=str(r["id"])
    if source=="osm":
        category=next((m[t[k]] for k,m in OSM.items() if t.get(k) in m),None)
        name=t.get("name") or t.get("name:ar") or t.get("name:en")
        ar=t.get("name:ar"); en=t.get("name:en")
        lon=r.get("lon"); lat=r.get("lat")
        address=t.get("addr:full") or " ".join(filter(None,(t.get("addr:housenumber"),t.get("addr:street"))))
        primary={t.get("amenity"),t.get("shop")}; secondary={k for k in PROHIBITED|{"drink:alcohol"} if t.get(k) in ("yes","true","1")}
        status="unknown"
        if any(k.split(":")[0] in ("abandoned","demolished","removed","razed","disused","closed","was") and v!="no" for k,v in t.items()) or t.get("opening_hours") in ("off","closed") or t.get("temporary")=="closed":
            status="closed"
        if t.get("access") in ("private","no"): status="private"
        phone=t.get("phone") or t.get("contact:phone")
        website=t.get("website") or t.get("contact:website")
        brand=t.get("brand:wikidata"); brand_name=t.get("brand")
        license_id="ODbL-1.0"; attribution="© OpenStreetMap contributors"
    else:
        taxonomy=r.get("taxonomy") or {}; basic=r.get("basic_category")
        path=[taxonomy.get("primary"),*reversed(taxonomy.get("hierarchy") or []),basic]
        category=next((CATEGORIES[x] for x in path if x in CATEGORIES),None)
        names=r.get("names") or {}; common=names.get("common") or {}
        name=names.get("primary"); ar=common.get("ar"); en=common.get("en")
        lon=r.get("longitude"); lat=r.get("latitude")
        address=next((x["freeform"] for x in r.get("addresses") or [] if x.get("freeform")),None)
        primary=set(path); secondary=set(taxonomy.get("alternates") or [])
        status=r.get("operating_status") or "unknown"; phone=next(iter(r.get("phones") or []),None)
        website=next(iter(r.get("websites") or []),None)
        brand=(r.get("brand") or {}).get("wikidata"); brand_name=((r.get("brand") or {}).get("names") or {}).get("primary")
        sources=r.get("sources") or []
        licenses={x.get("license") for x in sources}
        license_id="; ".join(sorted(x for x in licenses if x)) if sources and None not in licenses and licenses<={"CDLA-Permissive-2.0","Apache-2.0","CC0-1.0","ODbL-1.0"} else None
        datasets=sorted({x.get("dataset") for x in sources if x.get("dataset")})
        attribution="Overture Maps Foundation; "+", ".join(datasets)
        if "foursquare" in " ".join(datasets).lower(): attribution+="; © 2026 Foursquare Labs, Inc. All rights reserved. See backend/licenses/Foursquare-NOTICE.html."
    reason=None
    if primary&PROHIBITED: reason="prohibited_primary_source"
    elif not category:
        if source=="overture" and not basic and not any(path): reason="unclassified_source"
        else: return None
    elif secondary&(PROHIBITED|{"drink:alcohol"}) or normalized(name) in (PROHIBITED|{"بار","حانة","خمارة","ملهى ليلي","كازينو"}): reason="mixed_or_ambiguous"
    elif rid in HOLDS: reason="conflicting_branch_evidence"
    elif status not in ("unknown","open","operating"): reason="closed_or_unverified_access"
    elif not license_id: reason="unverified_source_license"
    elif not normalized(name) or len(name)>200 or any(len(x)>200 for x in (ar or "",en or "")): reason="unverified_name"
    elif source=="overture" and (r.get("confidence") or 0)<0.75: reason="low_source_confidence"
    return dict(source=source,typ=typ,external=rid,category=category,name=name,en=en,ar=ar,lat=lat,lon=lon,address=address,normal=normalized(name),
                phone=(phone or "")[:100] or None,website=website if website and website.startswith(("https://","http://")) and len(website)<=2048 else None,
                brand=brand,brand_name=brand_name,status="open" if status in ("open","operating") else "unknown",license=license_id,attribution=attribution,
                reason=reason,raw=r)

def main():
    parser=argparse.ArgumentParser(description=__doc__)
    for arg in ("geography","observations","output"): parser.add_argument("--"+arg,type=Path,required=True)
    args=parser.parse_args()
    govs,areas,shapes,excluded=geography(args.geography)
    rows=[]; manifests=[]; near=defaultdict(list); by_address=defaultdict(list); by_point=defaultdict(list); brands={}
    wikidata=doc(checked(args.geography/"catalog-wikidata-brands.json"))["entities"]
    for src in ("osm","overture"):
        path=checked(args.observations/(src+"-all.ndjson"))
        manifest=doc(args.observations/(src+"-all.manifest.json"))
        if not manifest["complete"] or manifest["sha256"]!=DIGESTS[path.name] or manifest["source"]!=src or manifest["country"]!="EG": raise ValueError("Snapshot manifest mismatch")
        counts=Counter(); identities=set()
        run=key("run",src,manifest["sha256"])
        with path.open(encoding="utf8") as records:
            for line in records:
                env=json.loads(line); region=env["region"]; counts[region]+=1
                r=observe(src,env["record"])
                if not r: continue
                ident=(r["typ"],r["external"])
                if ident in identities: raise ValueError("Duplicate source identifier")
                identities.add(ident)
                r.update(run=run,region=region,id=key(src,*ident),area=None,brand_id=None,release=manifest["release"])
                if not r["reason"]:
                    point=Point(r["lon"],r["lat"])
                    matches=[i for i,p in shapes[region] if p.covers(point)]
                    if len(matches)!=1: r["reason"]="unresolved_area"
                    else:
                        r["area"]=matches[0]
                        near[(region,r["normal"])].append(r)
                        by_point[(r["lat"],r["lon"])].append(r)
                        for alias in {normalized(r["ar"]),normalized(r["en"])} - {"",r["normal"]}:
                            near[(region,alias)].append(r)
                        if r["address"] and len(normalized(r["address"]))>=8:
                            by_address[(r["area"],r["normal"],normalized(r["address"]))].append(r)
                rows.append(r)
        if dict(counts)!=manifest["records"] or set(counts)!=REGIONS: raise ValueError("Provider coverage mismatch")
        manifests.append(dict(id=run,source=src,release=manifest["release"],digest=manifest["sha256"],regions=counts,processed=sum(counts.values())))
    for group in by_address.values():
        if len(group)>1:
            for r in group: r["reason"]="duplicate_name_and_address"
    for group in by_point.values():
        if len(group)>1:
            for r in group: r["reason"]="coincident_source_coordinates"
    for group in near.values():
        for idx,r in enumerate(group):
            for other in group[:idx]:
                if (r["lat"]-other["lat"])**2+(0.86*(r["lon"]-other["lon"]))**2 < (100/111000)**2:
                    r["reason"]=other["reason"]="nearby_same_name"
    for r in rows:
        wd=wikidata.get(r["brand"]); label=r["brand_name"]
        if r["reason"] or not wd or not label: continue
        labels={k:v["value"] for k,v in wd.get("labels",{}).items() if k in ("ar","en")}
        aliases=[v["value"] for k in ("ar","en") for v in wd.get("aliases",{}).get(k,[])]
        if normalized(label) not in {normalized(x) for x in [*aliases,*labels.values()]}: continue
        r["brand_id"]=key("brand",r["brand"])
        brands[r["brand"]]=dict(id=r["brand_id"],external=r["brand"],name=labels.get("en") or label,en=labels.get("en"),ar=labels.get("ar"))
    with args.output.open("w",encoding="utf8",newline="") as out:
        out.write("\\set ON_ERROR_STOP on\nBEGIN;\n")
        out.write((HERE/"catalog-guard.sql").read_text(encoding="utf8"))
        for table,values in (("v2_gov",govs),("v2_area",areas),("v2_brand",brands.values()),("v2_run",manifests),("v2_observation",rows)):
            copy_rows(out,table,values)
        out.write((HERE/"catalog-load.sql").read_text(encoding="utf8"))
        out.write("\nCOMMIT;\n")
    print(json.dumps({"governorates":len(govs),"areas":len(areas),"areas_held":excluded,"brands":len(brands),"observation_outcomes":Counter(r["reason"] or "accepted" for r in rows)},indent=2))

if __name__=="__main__":
    main()
