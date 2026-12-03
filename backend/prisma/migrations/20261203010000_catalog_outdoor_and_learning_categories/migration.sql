INSERT INTO category_groups (id, name_en, name_ar) VALUES
  ('outdoor', 'Outdoors', 'أماكن مفتوحة'),
  ('culture', 'Culture', 'ثقافة'),
  ('social', 'Social', 'لقاءات اجتماعية'),
  ('activities', 'Activities', 'أنشطة')
ON CONFLICT (id) DO NOTHING;

-- Preserve existing policy decisions, including for any category already present.
WITH added_categories AS (
INSERT INTO place_categories (id, category_group_id, name_en, name_ar, icon_key, map_pin_asset_key, sort_order) VALUES
  ('beaches', 'outdoor', 'Beaches', 'شواطئ', 'landscape', 'assets/map/pins/outdoor_attractions.png', 44),
  ('waterfronts', 'outdoor', 'Waterfronts and Promenades', 'واجهات مائية ومماشٍ', 'landscape', 'assets/map/pins/outdoor_attractions.png', 45),
  ('libraries', 'culture', 'Libraries', 'مكتبات عامة', 'account_balance', 'assets/map/pins/historical_attractions.png', 46),
  ('coworking_spaces', 'social', 'Coworking Spaces', 'مساحات عمل مشتركة', 'groups', 'assets/map/pins/social_clubs.png', 47),
  ('study_spaces', 'culture', 'Study Spaces', 'مساحات مذاكرة', 'account_balance', 'assets/map/pins/historical_attractions.png', 48),
  ('horse_riding', 'activities', 'Horse Riding', 'ركوب الخيل', 'hiking', 'assets/map/pins/adventure_activities.png', 49)
ON CONFLICT (id) DO NOTHING RETURNING id
)
UPDATE place_eligibility_policies AS policy
SET rules = jsonb_set(policy.rules, '{allowed_categories}', (
  SELECT jsonb_agg(category ORDER BY category)
  FROM (
    SELECT jsonb_array_elements_text(policy.rules -> 'allowed_categories') AS category
    UNION
    SELECT id FROM added_categories
  ) AS categories
))
FROM countries AS country
WHERE policy.country_id = country.id AND country.iso2 = 'EG' AND policy.is_active
  AND EXISTS (SELECT 1 FROM added_categories)
  AND jsonb_typeof(policy.rules -> 'allowed_categories') = 'array';
