-- Disposable loopback PostgreSQL only. All synthetic inputs, including catalog revisions, roll back.
\set ON_ERROR_STOP on
BEGIN;
DO $$ BEGIN
 IF current_database() NOT IN ('yalla_v2_integrity','yalla_v2_rehearsal','yalla_test_v2_integrity') OR coalesce(inet_server_addr()::text,'') NOT IN ('127.0.0.1/32','::1/128','')
 THEN RAISE EXCEPTION 'Disposable local V2 database required'; END IF;
END $$;
SET LOCAL plpgsql.check_asserts=on;
CREATE FUNCTION pg_temp.reject(stmt text, expected text) RETURNS void LANGUAGE plpgsql AS $$
BEGIN
 BEGIN EXECUTE stmt; EXCEPTION WHEN OTHERS THEN
 IF SQLSTATE=expected THEN RETURN; END IF;
 RAISE EXCEPTION 'Expected SQLSTATE %, received % (%)',expected,SQLSTATE,SQLERRM; END;
 RAISE EXCEPTION 'Invalid write succeeded. Expected SQLSTATE %',expected;
END $$;
DO $$
DECLARE
 eg uuid; gov uuid; district uuid; venue uuid; b uuid; grp uuid; outing uuid; choice uuid; choice2 uuid; invite uuid; image uuid; proof uuid;
 s uuid; s2 uuid; p uuid; q uuid; calc uuid; rec uuid; search uuid; batch uuid; source uuid; rev bigint; v integer; token uuid;
BEGIN
 INSERT INTO countries(iso2,iso3,name_en,name_ar,calling_code,default_currency,default_language,supported_languages,default_timezone,supported_timezones,center_latitude,center_longitude,default_zoom,is_active)
 VALUES ('EG','EGY','Fixture','Fixture','+20','EGP','ar',ARRAY['ar'],'Africa/Cairo',ARRAY['Africa/Cairo'],30,31,6,true) ON CONFLICT (iso2) DO NOTHING;
 SELECT id INTO eg FROM countries WHERE iso2='EG';
 INSERT INTO users(id,name,phone) VALUES ('v2-fixture-one','Fixture 1','+12025550101'),('v2-fixture-two','Fixture 2','+12025550102');
 ASSERT NOT (SELECT automatic_routing_usage FROM user_location_privacy WHERE user_id='v2-fixture-one');
 ASSERT NOT (SELECT whatsapp_enabled FROM user_notification_preferences WHERE user_id='v2-fixture-one');
 PERFORM pg_temp.reject($q$UPDATE user_location_privacy SET automatic_routing_usage=true WHERE user_id='v2-fixture-one'$q$,'23514');
 INSERT INTO governorates(country_id,name_en,name_ar,normalized_name,status) VALUES(eg,'Fixture','Fixture','fixture','verified') RETURNING id INTO gov;
 INSERT INTO areas(governorate_id,name_en,name_ar,normalized_name,area_type,boundary,status)
 VALUES(gov,'Test','Test','test','locality',ST_Multi(ST_MakeEnvelope(30,29,32,31,4326)),'verified') RETURNING id INTO district;
 INSERT INTO category_groups(id,name_en,name_ar) VALUES('v2-fixture','Test','Test');
 INSERT INTO place_categories(id,category_group_id,name_en,name_ar,icon_key,map_pin_asset_key) VALUES('v2-fixture','v2-fixture','Test','Test','x','x');
 INSERT INTO places(area_id,category_id,name,normalized_name,latitude,longitude,operational_status,publication_status,eligibility_status)
 VALUES (district,'v2-fixture','Example','example',30,31,'open','published','eligible') RETURNING id INTO venue;
 ASSERT (SELECT ST_X(location)=31 AND ST_Y(location)=30 FROM places WHERE id=venue);
 PERFORM pg_temp.reject(format('UPDATE places SET latitude=33 WHERE id=%L',venue),'23514');
 PERFORM pg_temp.reject(format('UPDATE areas SET status=''inactive'' WHERE id=%L',district),'23514');
 INSERT INTO brands(name,normalized_name,identity_key,verification_status) VALUES('B','b','v2-fixture','verified') RETURNING id INTO b;
 PERFORM pg_temp.reject(format('UPDATE places SET brand_id=%L WHERE id=%L',b,venue),'23514');
 INSERT INTO brand_markets(brand_id,country_id) VALUES(b,eg);
 UPDATE places SET brand_id=b WHERE id=venue;
 PERFORM pg_temp.reject(format('DELETE FROM brand_markets WHERE brand_id=%L',b),'23503');
 INSERT INTO place_reviews(place_id,user_id,rating,review_text,moderation_status) VALUES(venue,'v2-fixture-one',4,'text','visible');
 ASSERT (SELECT rating_count=1 AND rating_sum=4 AND written_review_count=1 FROM place_rating_statistics WHERE place_id=venue);
 UPDATE place_reviews SET rating=5,review_text=NULL WHERE place_id=venue;
 ASSERT (SELECT five_star_count=1 AND four_star_count=0 AND written_review_count=0 FROM place_rating_statistics WHERE place_id=venue);
 UPDATE place_reviews SET moderation_status='hidden' WHERE place_id=venue;
 ASSERT (SELECT rating_count=0 AND rating_sum=0 FROM place_rating_statistics WHERE place_id=venue);
 INSERT INTO place_opening_days(place_id,weekday,day_status,source) VALUES(venue,'sunday','open','fixture'),(venue,'monday','open','fixture');
 INSERT INTO place_opening_intervals(place_id,weekday,opens_at,closes_at,closes_next_day) VALUES(venue,'sunday','22:00','02:00',true);
 PERFORM pg_temp.reject(format('INSERT INTO place_opening_intervals(place_id,weekday,opens_at,closes_at) VALUES(%L,''monday'',''01:00'',''03:00'')',venue),'23514');
 INSERT INTO place_opening_intervals(place_id,weekday,opens_at,closes_at) VALUES(venue,'monday','02:00','04:00');
 INSERT INTO media_assets(storage_type,purpose,external_url,visibility,status) VALUES('external','place_image','https://example.invalid/fixture','public','ready') RETURNING id INTO image;
 PERFORM pg_temp.reject(format('INSERT INTO place_images(place_id,media_asset_id,image_role,identity_status,publication_status) VALUES(%L,%L,''cover'',''verified'',''published'')',venue,image),'23514');
 INSERT INTO media_provenance(media_asset_id,provider,source_url,rights_status,availability_status) VALUES(image,'fixture','https://example.invalid/source','approved','available') RETURNING id INTO proof;
 INSERT INTO place_images(place_id,media_asset_id,image_role,identity_status,publication_status) VALUES(venue,image,'cover','verified','published');
 UPDATE media_provenance SET rights_status='rejected' WHERE id=proof;
 ASSERT (SELECT publication_status='draft' FROM place_images WHERE media_asset_id=image);
 INSERT INTO groups(owner_id,name) VALUES('v2-fixture-one','fixture') RETURNING id INTO grp;
 PERFORM pg_temp.reject('SET CONSTRAINTS groups_id_owner_id_fkey IMMEDIATE','23503');
 INSERT INTO group_members(group_id,user_id) VALUES(grp,'v2-fixture-one');
 INSERT INTO group_invitations(group_id,invited_by_user_id,invited_phone,status,expires_at)
 VALUES(grp,'v2-fixture-one','+12025550102','pending',now()+interval '1 hour') RETURNING id INTO invite;
 PERFORM pg_temp.reject(format('INSERT INTO group_invitations(group_id,invited_by_user_id,invited_phone,status,expires_at) VALUES(%L,''v2-fixture-one'',''+12025550102'',''pending'',now()+interval ''1 hour'')',grp),'23505');
 UPDATE group_invitations SET status='accepted',invitee_user_id='v2-fixture-two' WHERE id=invite;
 ASSERT EXISTS(SELECT FROM group_members WHERE group_id=grp AND user_id='v2-fixture-two');
 INSERT INTO outings(group_id,created_by,title,outing_type,occasion,status,scheduled_at) VALUES(grp,'v2-fixture-one','Test','group','none','voting',now()+interval '1 day') RETURNING id INTO outing;
 INSERT INTO outing_participants(outing_id,user_id,participation_source,status) VALUES(outing,'v2-fixture-one','creator','accepted'),(outing,'v2-fixture-two','group_membership','accepted');
 INSERT INTO outing_vote_options(outing_id,snapshot_name,latitude,longitude) VALUES(outing,'Fixture A',30,31) RETURNING id INTO choice;
 INSERT INTO outing_vote_options(outing_id,snapshot_name,latitude,longitude) VALUES(outing,'Fixture B',30,31.5) RETURNING id INTO choice2;
 INSERT INTO outing_voting_rounds(outing_id,round_number,status,starts_at,ends_at) VALUES(outing,1,'active',now()-interval '1 hour',now()+interval '1 hour');
 INSERT INTO outing_voting_round_options(outing_id,round_number,option_id) VALUES(outing,1,choice),(outing,1,choice2);
 UPDATE outings SET current_round_number=1 WHERE id=outing;
 INSERT INTO outing_votes(outing_id,round_number,option_id,user_id) VALUES(outing,1,choice,'v2-fixture-one'),(outing,1,choice2,'v2-fixture-one'),(outing,1,choice,'v2-fixture-two');
 UPDATE outing_voting_rounds SET ends_at=now()-interval '1 minute' WHERE outing_id=outing;
 PERFORM pg_temp.reject(format('INSERT INTO outing_votes(outing_id,round_number,option_id,user_id) VALUES(%L,1,%L,''v2-fixture-two'')',outing,choice2),'23514');
 PERFORM v2_close_voting(outing); PERFORM v2_close_voting(outing);
 ASSERT (SELECT status='confirmed' AND winning_option_id=choice AND location_name='Fixture A' FROM outings WHERE id=outing);
 INSERT INTO chat_messages(outing_id,sender_id,client_message_id,text) VALUES(outing,'v2-fixture-two',gen_random_uuid(),'fixture');
 UPDATE chat_messages SET deleted_at=now() WHERE outing_id=outing;
 ASSERT (SELECT text IS NULL FROM chat_messages WHERE outing_id=outing);
 INSERT INTO meetup_sessions(session_type,created_by_user_id,status,expires_at) VALUES('standalone','v2-fixture-one','active',now()+interval '1 hour') RETURNING id INTO s;
 INSERT INTO meetup_sessions(session_type,created_by_user_id,status,expires_at) VALUES('standalone','v2-fixture-two','active',now()+interval '1 hour') RETURNING id INTO s2;
 INSERT INTO meetup_participants(meetup_session_id,participant_type,user_id,participation_status,location_status)
 VALUES(s,'registered_user','v2-fixture-one','accepted','available') RETURNING id INTO p;
 INSERT INTO meetup_participants(meetup_session_id,participant_type,user_id,participation_status,location_status)
 VALUES(s2,'registered_user','v2-fixture-two','accepted','available') RETURNING id INTO q;
 INSERT INTO saved_locations(user_id,name,location_type,latitude,longitude) VALUES('v2-fixture-one','Fixture','custom',30,31) RETURNING id INTO source;
 INSERT INTO default_starting_locations(user_id,saved_location_id) VALUES('v2-fixture-one',source);
 ASSERT NOT v2_routing_allowed(p);
 PERFORM pg_temp.reject(format('INSERT INTO default_starting_locations(user_id,saved_location_id) VALUES(''v2-fixture-two'',%L)',source),'23503');
 UPDATE user_location_privacy SET automatic_routing_usage=true,consent_at=now(),consent_policy_version='smart-meetup-location-v1' WHERE user_id='v2-fixture-one' RETURNING authorization_revision INTO token;
 ASSERT v2_routing_allowed(p);
 SELECT input_version INTO v FROM meetup_sessions WHERE id=s;
 INSERT INTO meetup_calculations(meetup_session_id,input_version,attempt,input_fingerprint,status,optimization_policy_version,intended_participant_count,included_participant_count,unavailable_participant_count,expires_at)
 VALUES(s,v,1,repeat('a',64),'calculating','1',1,1,0,now()+interval '10 minutes') RETURNING id INTO calc;
 PERFORM pg_temp.reject(format('INSERT INTO meetup_calculation_participants(calculation_id,participant_id,transport_mode,input_fingerprint,routing_status) VALUES(%L,%L,''CAR'',repeat(''a'',64),''unavailable'')',calc,q),'23514');
 INSERT INTO meetup_calculation_participants(calculation_id,participant_id,transport_mode,input_fingerprint,authorization_revision,routing_status)
 VALUES(calc,p,'CAR',repeat('a',64),token,'included');
 INSERT INTO meetup_recommendations(calculation_id,place_id,rank,average_duration_seconds,minimum_duration_seconds,maximum_duration_seconds,total_duration_seconds,total_distance_meters,duration_spread_seconds,fairness_score,match_score,explanation_codes)
 VALUES(calc,venue,1,10,10,10,10,100,0,1,1,ARRAY[]::text[]) RETURNING id INTO rec;
 INSERT INTO meetup_travel_estimates(recommendation_id,participant_id,transport_mode,route_status,duration_seconds,distance_meters) VALUES(rec,p,'CAR','available',10,100);
 UPDATE meetup_calculations SET status='ready' WHERE id=calc;
 ASSERT EXISTS (SELECT FROM current_meetup_calculations WHERE id=calc);
 INSERT INTO meetup_discovery_searches(meetup_session_id,requester_id,request_key,input_version,configuration_fingerprint,random_seed,configuration_snapshot,status,expires_at)
 VALUES(s,'v2-fixture-one','fixture',v,repeat('a',64),gen_random_uuid(),'{}','running',now()+interval '10 minutes') RETURNING id INTO search;
 INSERT INTO meetup_discovery_batches(search_id,calculation_id,request_key,sequence,status) VALUES(search,calc,'fixture',1,'running') RETURNING id INTO batch;
 INSERT INTO meetup_discovery_results(search_id,batch_id,place_id,recommendation_id,position) VALUES(search,batch,venue,rec,1);
 PERFORM pg_temp.reject(format('UPDATE meetup_discovery_results SET position=51 WHERE search_id=%L',search),'23514');
 SET CONSTRAINTS ALL IMMEDIATE;
 UPDATE user_location_privacy SET automatic_routing_usage=false WHERE user_id='v2-fixture-one';
 ASSERT NOT v2_routing_allowed(p) AND NOT EXISTS(SELECT FROM current_meetup_calculations WHERE id=calc);
 ASSERT NOT EXISTS (SELECT FROM meetup_travel_estimates WHERE recommendation_id=rec);
 ASSERT (SELECT status='superseded' FROM meetup_discovery_searches WHERE id=search);
 ASSERT ARRAY(SELECT v2_preference_budget(x) FROM unnest(ARRAY['free','budget','moderate','expensive','luxury']) x)=ARRAY['affordable','affordable','moderate','expensive','expensive'];
 ASSERT (SELECT revision>0 FROM catalog_state WHERE catalog_key='places');
 PERFORM pg_temp.reject(format('UPDATE outings SET selected_place_id=%L WHERE id=%L',venue,outing),'23514');
 PERFORM pg_temp.reject(format('DELETE FROM outing_votes WHERE outing_id=%L',outing),'23514');

 -- An abandoned zero-vote round freezes and can be retried. Only tied options enter the revote.
 INSERT INTO outings(group_id,created_by,title,outing_type,occasion,status,scheduled_at) VALUES(grp,'v2-fixture-one','Tie fixture','group','none','voting',now()+interval '1 day') RETURNING id INTO outing;
 INSERT INTO outing_participants(outing_id,user_id,participation_source,status) VALUES(outing,'v2-fixture-one','creator','accepted'),(outing,'v2-fixture-two','group_membership','accepted');
 INSERT INTO outing_vote_options(outing_id,snapshot_name,latitude,longitude) VALUES(outing,'Tie A',30,31) RETURNING id INTO choice;
 INSERT INTO outing_vote_options(outing_id,snapshot_name,latitude,longitude) VALUES(outing,'Tie B',30,31.3) RETURNING id INTO choice2;
 INSERT INTO outing_voting_rounds(outing_id,round_number,status,starts_at,ends_at) VALUES(outing,1,'active',now()-interval '1 hour',now()-interval '30 minutes');
 INSERT INTO outing_voting_round_options(outing_id,round_number,option_id) VALUES(outing,1,choice),(outing,1,choice2);
 UPDATE outings SET current_round_number=1 WHERE id=outing;
 PERFORM v2_close_voting(outing);
 ASSERT (SELECT close_reason='zero_votes' FROM outing_voting_rounds WHERE outing_id=outing AND round_number=1);
 PERFORM v2_resolve_tie(outing,'v2-fixture-one',1,now()+interval '1 hour');
 ASSERT (SELECT count(*)=2 FROM outing_voting_round_options WHERE outing_id=outing AND round_number=2);
 UPDATE outing_voting_rounds SET starts_at=now()-interval '2 hours', ends_at=now()-interval '1 hour' WHERE outing_id=outing AND round_number=2;
 PERFORM v2_close_voting(outing);
 source:=v2_resolve_tie(outing,'v2-fixture-one',2);
 ASSERT source=ANY(ARRAY[choice,choice2]) AND source=v2_resolve_tie(outing,'v2-fixture-one',2);
 INSERT INTO notification_events(event_key,event_type,channel,recipient_user_id,recipient_phone,status,payload,next_attempt_at)
 VALUES('v2-fixture','system','whatsapp','v2-fixture-one','+12025550101','pending','{}',now()) RETURNING id INTO source;
 PERFORM pg_temp.reject(format('UPDATE notification_events SET status=''processing'',lease_token=gen_random_uuid(),lease_expires_at=now()+interval ''2 minutes'' WHERE id=%L',source),'23514');
 UPDATE user_notification_preferences SET whatsapp_enabled=true,whatsapp_policy_version='fixture',whatsapp_consent_at=now() WHERE user_id='v2-fixture-one';
 UPDATE notification_events SET status='processing',lease_token=gen_random_uuid(),lease_expires_at=now()+interval '2 minutes' WHERE id=source;
 UPDATE notification_events SET status='sent',lease_token=NULL,lease_expires_at=NULL,sent_at=now() WHERE id=source;

 DELETE FROM group_members WHERE group_id=grp AND user_id='v2-fixture-two';
 ASSERT NOT v2_can_participate(outing,'v2-fixture-two');
END $$;
ROLLBACK;
\echo 'V2 rollback integrity scenarios passed.'

-- The caller can supply a separate login provisioned by v2-runtime-grants.sql.
\if :{?runtime_role}
BEGIN;
INSERT INTO countries(iso2,iso3,name_en,name_ar,calling_code,default_currency,default_language,supported_languages,default_timezone,supported_timezones,center_latitude,center_longitude,default_zoom,is_active)
VALUES ('EG','EGY','Fixture','Fixture','+20','EGP','ar',ARRAY['ar'],'Africa/Cairo',ARRAY['Africa/Cairo'],30,31,6,true)
ON CONFLICT (iso2) DO NOTHING;

SET LOCAL ROLE :"runtime_role";
SET LOCAL plpgsql.check_asserts=on;
DO $$
DECLARE
 brand uuid;
 market_country uuid;
 previous_revision bigint;
BEGIN
 ASSERT NOT has_function_privilege(current_user,'v2_log_catalog_batch(catalog_changes_entity_type,text[])','EXECUTE');
 ASSERT NOT has_function_privilege(current_user,'v2_catalog_public_dependencies()','EXECUTE');
 INSERT INTO brands(name,normalized_name,identity_key,verification_status)
 VALUES('Restricted runtime fixture','restricted runtime fixture','v2-restricted-runtime-fixture','verified') RETURNING id INTO brand;
 SELECT id INTO STRICT market_country FROM countries WHERE iso2='EG';
 INSERT INTO brand_markets(brand_id,country_id) VALUES(brand,market_country);

 SELECT revision INTO STRICT previous_revision FROM catalog_state WHERE catalog_key='places';
 UPDATE brands SET name='Renamed restricted runtime fixture' WHERE id=brand;
 ASSERT (SELECT revision = previous_revision + 1 FROM catalog_state WHERE catalog_key='places');
 ASSERT EXISTS (SELECT FROM catalog_changes ch JOIN catalog_state st ON st.generation_id=ch.generation_id
   WHERE st.catalog_key='places' AND ch.revision=st.revision AND ch.entity_type='brand' AND ch.entity_id=brand::text);
END $$;
ROLLBACK;
\echo 'V2 restricted runtime catalog rollback scenario passed.'
\endif


