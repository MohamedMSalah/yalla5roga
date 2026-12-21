\set ON_ERROR_STOP on
-- This batch attaches reviewed evidence to existing physical place IDs.
-- Rehearse against a fresh restored catalogue before using the production mode.
\if :{?fixture}
 SELECT current_database()='yalla_test_branches_restore'
    AND inet_server_addr()='127.0.0.1'::inet AS correct_target \gset
\else
 SELECT current_database()='yalla5roga_database_v2'
    AND current_setting('neon.branch_id',true)='br-fragrant-heart-avfm4h2t' AS correct_target \gset
\endif
\if :correct_target
\else
 \echo Unexpected catalogue database. No changes made.
 \quit 3
\endif

BEGIN;
SET LOCAL lock_timeout='5s';
SET LOCAL statement_timeout='90s';
SET LOCAL search_path=pg_catalog,public;

CREATE TEMP TABLE reviewed_brands (
    identity_key text PRIMARY KEY,
    name text NOT NULL,
    normalized_name text NOT NULL,
    identity_url text NOT NULL,
    existing_brand_id uuid UNIQUE
) ON COMMIT DROP;
CREATE TEMP TABLE reviewed_branches (
    identity_key text NOT NULL REFERENCES reviewed_brands(identity_key),
    place_id uuid PRIMARY KEY,
    expected_name text NOT NULL,
    expected_address text,
    expected_area_id uuid NOT NULL,
    location_url text NOT NULL,
    corroboration_url text NOT NULL
) ON COMMIT DROP;

INSERT INTO reviewed_brands VALUES
    ('reviewed:pottery-cafe-eg', 'Pottery Cafe', 'pottery cafe', 'https://yellowpages.com.eg/en/profile/pottery-cafe/431264', NULL),
    ('official:bcs1929.com', 'Brazilian Coffee Stores', 'brazilian coffee stores', 'https://bcs1929.com/', NULL),
    ('reviewed:italian-portofino-alexandria', 'Italian Portofino', 'italian portofino', 'https://yellowpages.com.eg/en/profile/italian-portofino/135942', NULL);

INSERT INTO reviewed_branches VALUES
    ('reviewed:pottery-cafe-eg', '6b06c356-4f65-555b-866f-86e02f50535f', 'Pottery Cafe', 'Ankara', 'd3864f5f-94a5-527c-918d-3c1e7455077f', 'https://yellowpages.com.eg/en/profile/pottery-cafe/431264', 'https://egmaps.com/brand?id=0640b3f4-a9b6-49de-8f88-93427de5f222&lang=en'),
    ('reviewed:pottery-cafe-eg', 'f1b45511-d5b6-5cec-b0e0-b8f2bf52924b', 'Pottery Cafe', 'The Courtyard', 'c0c6d67f-48e5-513a-9870-3390da571706', 'https://yellowpages.com.eg/en/profile/pottery-cafe/431264', 'https://mail.menuegypt.com/pottery-cafe?menu=17'),
    ('reviewed:pottery-cafe-eg', '63c43d30-2393-5298-80d5-6e41f85851e6', 'Pottery Cafe', '14 ش 9', '0735b9f5-7ebb-51ca-a76f-1a5de94d08ae', 'https://yellowpages.com.eg/en/profile/pottery-cafe/431264', 'https://mail.menuegypt.com/pottery-cafe?menu=17'),
    ('reviewed:pottery-cafe-eg', '0ec9da26-2d75-5d46-9e72-476d026d3746', 'Pottery Cafe', 'Mall of Arabia', 'c0c9de38-a01b-5d38-992b-c495c0d8913f', 'https://yellowpages.com.eg/en/profile/pottery-cafe/431264', 'https://mail.menuegypt.com/pottery-cafe?menu=17'),
    ('reviewed:pottery-cafe-eg', 'edc13823-acdb-5f6e-cf52-bb34210e87db', 'Pottery Cafe', 'Sodic The HUB, Beverly Hills', '62198ea8-a43e-50a6-bba4-4e972acb7108', 'https://dalil140.com/company/en/441518-pottery-cafe', 'https://www.talabat.com/egypt/restaurant/517521/pottery-cafe-el-sheikh-zayed--beverly-hillsel-sheikh-zayed--beverly-hills?aid=8000'),
    ('official:bcs1929.com', 'fa6fd597-4c44-5e86-b9c3-db3e51531124', 'Brazilian Coffee Stores', '97 Abd El Salam Aref St', '1d209c31-4f6d-5504-8b4b-58591455e0c1', 'https://dalil140.com/company/en/441166-brazilian-coffee', 'https://www.findglocal.com/EG/Alexandria/296766867159427/Brazilian-coffee-stores'),
    ('official:bcs1929.com', '2cf3cc93-ee89-5af3-82fe-7863ffa6e32a', 'Brazilian Coffee Stores', '20 شارع صلاح سالم', 'be85f716-0262-56d0-a6aa-686406488427', 'https://dalil140.com/branches/en/46648-brazilian-coffee', 'https://restaurantguru.com/Brazilian-coffee-stores-Alexandria'),
    ('reviewed:italian-portofino-alexandria', '084ec732-d9ae-56f5-89d9-faaceee86968', 'Portofino', 'Camp Shizar، 52 El Guish Rd', '6360ff78-cd2d-53d8-9a75-ac612ffc3513', 'https://yellowpages.com.eg/en/profile/italian-portofino/135942', 'https://welpstar.com/en/biz/portofino'),
    ('reviewed:italian-portofino-alexandria', '3e225bb4-9338-538b-9134-ee108661fb2f', 'Portofino', '441 El-Gaish Rd', '1d209c31-4f6d-5504-8b4b-58591455e0c1', 'https://yellowpages.com.eg/en/profile/italian-portofino/135942', 'https://welpstar.com/en/biz/portofino');

\ir ../../../../backend/scripts/egypt27/branches/publish-reviewed.sql
COMMIT;
