BEGIN;
SET LOCAL lock_timeout = '3s';

CREATE OR REPLACE VIEW discoverable_places AS
SELECT p.*
FROM places p
JOIN areas a ON a.id = p.area_id
JOIN governorates g ON g.id = a.governorate_id
JOIN countries c ON c.id = g.country_id
JOIN place_categories k ON k.id = p.category_id
JOIN category_groups cg ON cg.id = k.category_group_id
WHERE p.publication_status = 'published'
  AND p.eligibility_status = 'eligible'
  AND p.operational_status <> 'permanently_closed'
  AND a.status = 'verified'
  AND g.status = 'verified'
  AND c.is_active
  AND k.is_active
  AND cg.is_active
  -- Separate the predicates so PostgreSQL can join each source identity once.
  AND NOT EXISTS (
    SELECT 1 FROM place_suppressions x
    WHERE x.country_id = c.id AND x.is_active AND x.place_id = p.id
  )
  AND NOT EXISTS (
    SELECT 1 FROM place_sources ps
    JOIN place_suppressions x
      ON (x.source_id, x.object_type, x.external_id) = (ps.source_id, ps.object_type, ps.external_id)
    WHERE ps.place_id = p.id AND x.country_id = c.id AND x.is_active
  );

COMMIT;
