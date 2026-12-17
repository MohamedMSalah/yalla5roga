"""Select only relevant CC0 members from the ATP 2026-12-05 build. Never execute downloaded code."""
import hashlib, io, json, pathlib, struct, sys, zipfile, zlib
root=pathlib.Path('.places-data/egypt27/metro')
out=pathlib.Path('.places-data/egypt27/cities/atp')
out.mkdir(exist_ok=True, parents=True)
tail=(root/'atp-tail.bin').read_bytes()
archive=zipfile.ZipFile(io.BytesIO(tail))
wanted='burger_king_eg mcdonalds_eg dominos_pizza_eg starbucks_mena paul_arabia auntie_annes hard_rock chilis applebees the_cheesecake_factory texas_roadhouse costa_coffee papa_johns ihop nandos dairy_queen subway'.split()
members=[]
for name in wanted:
    try:
        member=archive.getinfo('output/'+name+'.geojson')
    except KeyError:
        continue
    if member.compress_size>4000000 or member.file_size>70000000 or not member.compress_size:
        continue
    pos=3229951148-len(tail)+member.header_offset
    assert 0<pos<3229951148
    members.append(dict(name=name,start=pos,end=pos+member.compress_size+400,crc=member.CRC))
    if '--verify' not in sys.argv:
        continue
    data=(out/(name+'.bin')).read_bytes()
    size,extra=struct.unpack_from('<HH',data,26)
    assert data[:4]==b'PK\003\004' and data[30:30+size].decode()==member.filename
    offset=30+size+extra
    payload=data[offset:offset+member.compress_size]
    if member.compress_type==8:
        payload=zlib.decompress(payload,-15)
    assert len(payload)==member.file_size and zlib.crc32(payload)==member.CRC
    rows=json.loads(payload)['features']
    selected=[]
    for row in rows:
        geom=row.get('geometry') or {}
        if geom.get('type')!='Point':continue
        x,y=geom['coordinates'][:2]
        if 28<=x<=33 and 27<=y<=32:
            selected.append(row)
    print(name,len(rows),len(selected))
    members[-1].update(total=len(rows),bbox=len(selected),sha256=hashlib.sha256(payload).hexdigest())
    (out/(name+'.json')).write_text(json.dumps(selected,ensure_ascii=False),encoding='utf8')
(out/'members.json').write_text(json.dumps(members,indent=2),encoding='utf8')
