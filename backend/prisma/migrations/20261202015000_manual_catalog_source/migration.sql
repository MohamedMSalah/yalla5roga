BEGIN;

-- Curator-managed venues use operator-provisioned provenance.
INSERT INTO data_sources (id,name,default_license,attribution)
VALUES ('manual','Yalla 5roga manual catalog','proprietary','Yalla 5roga catalog curators')
ON CONFLICT (id) DO NOTHING;

COMMIT;
