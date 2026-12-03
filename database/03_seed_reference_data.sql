-- Reference seed for a migrated V2 database. Safe to repeat.
BEGIN;
DO $$ BEGIN
 IF NOT EXISTS (SELECT 1 FROM _prisma_migrations WHERE migration_name='20261202000000_database_v2_initial' AND finished_at IS NOT NULL AND rolled_back_at IS NULL)
 THEN RAISE EXCEPTION 'Database V2 baseline required'; END IF;
END $$;
INSERT INTO countries
 (id,iso2,iso3,name_en,name_ar,calling_code,default_currency,default_language,supported_languages,default_timezone,supported_timezones,flag_key,center_latitude,center_longitude,default_zoom,is_active)
 VALUES ('00000000-0000-4000-8000-000000004818','EG','EGY','Egypt','مصر','+20','EGP','ar',ARRAY['ar','en'],'Africa/Cairo',ARRAY['Africa/Cairo'],'eg',26.8,30.8,5.8,true)
 ON CONFLICT (iso2) DO NOTHING;
INSERT INTO category_groups (id,name_en,name_ar) VALUES
  ('food_drinks', 'Food and drinks', 'مأكولات ومشروبات'),
  ('entertainment', 'Entertainment', 'ترفيه'),
  ('activities', 'Activities', 'أنشطة'),
  ('social', 'Social', 'لقاءات اجتماعية'),
  ('shopping', 'Shopping', 'تسوق'),
  ('outdoor', 'Outdoors', 'أماكن مفتوحة'),
  ('culture', 'Culture', 'ثقافة')
ON CONFLICT DO NOTHING;
INSERT INTO place_categories (id,category_group_id,name_en,name_ar,icon_key,map_pin_asset_key,sort_order) VALUES
  ('restaurants', 'food_drinks', 'Restaurants', 'مطاعم', 'restaurant', 'assets/map/pins/restaurants.png', 0),
  ('fast_food', 'food_drinks', 'Fast Food', 'وجبات سريعة', 'fastfood', 'assets/map/pins/fast_food.png', 1),
  ('cafes', 'food_drinks', 'Cafes', 'كافيهات', 'local_cafe', 'assets/map/pins/cafes.png', 2),
  ('coffee_shops', 'food_drinks', 'Coffee Shops', 'محلات قهوة', 'coffee', 'assets/map/pins/coffee_shops.png', 3),
  ('bakeries', 'food_drinks', 'Bakeries', 'مخابز', 'bakery_dining', 'assets/map/pins/bakeries.png', 4),
  ('dessert_shops', 'food_drinks', 'Dessert Shops', 'محلات حلويات', 'cake', 'assets/map/pins/dessert_shops.png', 5),
  ('ice_cream', 'food_drinks', 'Ice Cream Shops', 'آيس كريم', 'icecream', 'assets/map/pins/ice_cream.png', 6),
  ('cinemas', 'entertainment', 'Cinemas', 'سينمات', 'movie', 'assets/map/pins/cinemas.png', 7),
  ('bowling', 'entertainment', 'Bowling', 'بولينج', 'sports', 'assets/map/pins/bowling.png', 8),
  ('escape_rooms', 'entertainment', 'Escape Rooms', 'غرف الهروب', 'lock', 'assets/map/pins/escape_rooms.png', 9),
  ('gaming_centers', 'entertainment', 'Gaming Centers', 'مراكز ألعاب', 'sports_esports', 'assets/map/pins/gaming_centers.png', 10),
  ('arcades', 'entertainment', 'Arcades', 'ألعاب أركيد', 'sports_esports', 'assets/map/pins/arcades.png', 11),
  ('vr_centers', 'entertainment', 'VR Centers', 'واقع افتراضي', 'view_in_ar', 'assets/map/pins/vr_centers.png', 12),
  ('trampoline_parks', 'entertainment', 'Trampoline Parks', 'ترامبولين', 'sports_gymnastics', 'assets/map/pins/trampoline_parks.png', 13),
  ('amusement_parks', 'entertainment', 'Amusement Parks', 'ملاهي', 'attractions', 'assets/map/pins/amusement_parks.png', 14),
  ('billiards', 'entertainment', 'Billiards', 'بلياردو', 'sports', 'assets/map/pins/billiards.png', 15),
  ('parks', 'outdoor', 'Parks', 'حدائق عامة', 'park', 'assets/map/pins/parks.png', 16),
  ('gardens', 'outdoor', 'Gardens', 'حدائق نباتية', 'local_florist', 'assets/map/pins/gardens.png', 17),
  ('zoos', 'outdoor', 'Zoos', 'حدائق حيوان', 'pets', 'assets/map/pins/zoos.png', 18),
  ('picnic_areas', 'outdoor', 'Picnic Areas', 'أماكن نزهات', 'forest', 'assets/map/pins/picnic_areas.png', 19),
  ('outdoor_attractions', 'outdoor', 'Outdoor Attractions', 'معالم خارجية', 'landscape', 'assets/map/pins/outdoor_attractions.png', 20),
  ('shopping_malls', 'shopping', 'Shopping Malls', 'مولات', 'shopping_bag', 'assets/map/pins/shopping_malls.png', 21),
  ('shopping_centers', 'shopping', 'Shopping Centers', 'مراكز تسوق', 'store', 'assets/map/pins/shopping_centers.png', 22),
  ('markets', 'shopping', 'Markets', 'أسواق', 'storefront', 'assets/map/pins/markets.png', 23),
  ('karting', 'activities', 'Karting', 'كارتينج', 'sports_motorsports', 'assets/map/pins/karting.png', 24),
  ('sports_centers', 'activities', 'Sports Centers', 'مراكز رياضية', 'fitness_center', 'assets/map/pins/sports_centers.png', 25),
  ('ice_skating', 'activities', 'Ice Skating', 'تزلج على الجليد', 'sports', 'assets/map/pins/ice_skating.png', 26),
  ('indoor_activities', 'activities', 'Indoor Activities', 'أنشطة داخلية', 'sports_esports', 'assets/map/pins/indoor_activities.png', 27),
  ('adventure_activities', 'activities', 'Adventure Activities', 'أنشطة مغامرات', 'hiking', 'assets/map/pins/adventure_activities.png', 28),
  ('museums', 'culture', 'Museums', 'متاحف', 'museum', 'assets/map/pins/museums.png', 29),
  ('art_galleries', 'culture', 'Art Galleries', 'معارض فنية', 'palette', 'assets/map/pins/art_galleries.png', 30),
  ('historical_attractions', 'culture', 'Historical Attractions', 'معالم تاريخية', 'account_balance', 'assets/map/pins/historical_attractions.png', 31),
  ('cultural_centers', 'culture', 'Cultural Centers', 'مراكز ثقافية', 'theater_comedy', 'assets/map/pins/cultural_centers.png', 32),
  ('lounges', 'social', 'Lounges', 'لاونج', 'weekend', 'assets/map/pins/lounges.png', 33),
  ('social_clubs', 'social', 'Social Clubs', 'نوادي اجتماعية', 'groups', 'assets/map/pins/social_clubs.png', 34),
  ('group_activities', 'social', 'Group Activities', 'أنشطة جماعية', 'groups', 'assets/map/pins/group_activities.png', 35),
  ('water_parks', 'entertainment', 'Water Parks', 'ألعاب مائية', 'attractions', 'assets/map/pins/water_parks.png', 36),
  ('tourist_attractions', 'culture', 'Tourist Attractions', 'معالم سياحية', 'account_balance', 'assets/map/pins/tourist_attractions.png', 37),
  ('theaters', 'culture', 'Theaters', 'مسارح', 'theater_comedy', 'assets/map/pins/theaters.png', 38),
  ('football_fields', 'activities', 'Football Fields', 'ملاعب كرة قدم', 'sports', 'assets/map/pins/football_fields.png', 39),
  ('padel_courts', 'activities', 'Padel Courts', 'ملاعب بادل', 'sports', 'assets/map/pins/padel_courts.png', 40),
  ('swimming_pools', 'activities', 'Swimming Pools', 'حمامات سباحة', 'sports', 'assets/map/pins/swimming_pools.png', 41),
  ('kids_entertainment', 'entertainment', 'Kids Entertainment', 'ترفيه الأطفال', 'attractions', 'assets/map/pins/kids_entertainment.png', 42),
  ('family_entertainment', 'entertainment', 'Family Entertainment', 'ترفيه عائلي', 'groups', 'assets/map/pins/family_entertainment.png', 43),
  ('beaches', 'outdoor', 'Beaches', 'شواطئ', 'landscape', 'assets/map/pins/outdoor_attractions.png', 44),
  ('waterfronts', 'outdoor', 'Waterfronts and Promenades', 'واجهات مائية ومماشٍ', 'landscape', 'assets/map/pins/outdoor_attractions.png', 45),
  ('libraries', 'culture', 'Libraries', 'مكتبات عامة', 'account_balance', 'assets/map/pins/historical_attractions.png', 46),
  ('coworking_spaces', 'social', 'Coworking Spaces', 'مساحات عمل مشتركة', 'groups', 'assets/map/pins/social_clubs.png', 47),
  ('study_spaces', 'culture', 'Study Spaces', 'مساحات مذاكرة', 'account_balance', 'assets/map/pins/historical_attractions.png', 48),
  ('horse_riding', 'activities', 'Horse Riding', 'ركوب الخيل', 'hiking', 'assets/map/pins/adventure_activities.png', 49)
ON CONFLICT DO NOTHING;
INSERT INTO vibes (id,name_en,name_ar,icon_key,sort_order) VALUES
  ('chill_relax', 'Chill & Relax', 'هدوء واسترخاء', 'spa', 0),
  ('friends_hangout', 'Friends Hangout', 'خروجة أصحاب', 'groups', 1),
  ('romantic', 'Romantic', 'رومانسي', 'favorite', 2),
  ('family', 'Family', 'عائلي', 'family_restroom', 3),
  ('adventure', 'Adventure', 'مغامرة', 'hiking', 4),
  ('fun_games', 'Fun & Games', 'مرح وألعاب', 'sports_esports', 5),
  ('food_dining', 'Food & Dining', 'أكل ومطاعم', 'restaurant', 6),
  ('coffee_conversations', 'Coffee & Conversations', 'قهوة ودردشة', 'coffee', 7),
  ('outdoor_nature', 'Outdoor & Nature', 'طبيعة وهواء طلق', 'park', 8),
  ('shopping', 'Shopping', 'تسوق', 'shopping_bag', 9),
  ('movies', 'Movies', 'أفلام', 'movie', 10),
  ('culture_exploring', 'Culture & Exploring', 'ثقافة واستكشاف', 'museum', 11),
  ('sports_active', 'Sports & Active', 'رياضة ونشاط', 'fitness_center', 12),
  ('study_work', 'Study & Work', 'مذاكرة وشغل', 'school', 13),
  ('budget_friendly', 'Budget Friendly', 'اقتصادي', 'savings', 14),
  ('entertainment', 'Entertainment', 'ترفيه', 'attractions', 15),
  ('relaxing', 'Relaxing', 'استرخاء', 'spa', 16),
  ('date_night', 'Date Night', 'خروجة مسائية', 'favorite', 17),
  ('kids_friendly', 'Kids Friendly', 'مناسب للأطفال', 'family_restroom', 18),
  ('group_activities', 'Group Activities', 'أنشطة جماعية', 'groups', 19),
  ('luxury', 'Luxury', 'فاخر', 'favorite', 20),
  ('active', 'Active', 'حركة ونشاط', 'fitness_center', 21),
  ('photography', 'Photography', 'تصوير', 'landscape', 22)
ON CONFLICT DO NOTHING;
INSERT INTO data_sources (id,name,website,attribution) VALUES
  ('osm', 'OpenStreetMap', 'https://www.openstreetmap.org/copyright', '© OpenStreetMap contributors'),
  ('overture', 'Overture Maps Places', 'https://docs.overturemaps.org/attribution/', 'Overture Maps Foundation and attributed upstream datasets')
ON CONFLICT DO NOTHING;

INSERT INTO place_eligibility_policies (country_id,version,rules,is_active,created_at)
SELECT id,1,jsonb_build_object('allowed_categories',(SELECT jsonb_agg(id ORDER BY id) FROM place_categories WHERE is_active),
 'prohibited',to_jsonb(ARRAY['bar','pub','nightclub','night_club','disco','casino','gambling','gambling_venue','liquor_store','alcohol_store','wine_shop','alcohol','liquor','wine']),
 'secondary_prohibited','review','unknown','review','ambiguous_physical_identity','review'),true,now()
FROM countries WHERE iso2='EG' ON CONFLICT DO NOTHING;
COMMIT;
