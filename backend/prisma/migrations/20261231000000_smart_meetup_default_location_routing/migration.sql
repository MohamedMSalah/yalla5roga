-- Smart Meetup resolves each group member's default My Locations entry
-- automatically (recovering the earliest valid non-private saved location if
-- the default pointer is missing/invalid), honoring group exclusions and
-- per-location privacy modes without requiring a separate consent gate or
-- starting_location_overrides row.
CREATE OR REPLACE FUNCTION v2_routing_allowed(participant uuid) RETURNS boolean LANGUAGE sql STABLE AS $$
 SELECT coalesce((SELECT p.participation_status='accepted' AND p.location_status='available'
  AND s.status='active' AND s.expires_at>statement_timestamp()
  AND CASE WHEN p.participant_type='manual' THEN p.manual_latitude IS NOT NULL AND p.location_expires_at>statement_timestamp()
  ELSE v2_session_access(s.id,p.user_id) AND gp.routing_usage_override IS DISTINCT FROM false
   AND sl.id IS NOT NULL
   AND sl.privacy_mode IS DISTINCT FROM 'private'
   AND slgp.privacy_mode IS DISTINCT FROM 'private'
  END
 FROM meetup_participants p JOIN meetup_sessions s ON s.id=p.meetup_session_id
 LEFT JOIN group_location_privacy_overrides gp ON gp.group_id=s.group_id AND gp.user_id=p.user_id
 LEFT JOIN default_starting_locations d ON d.user_id=p.user_id
 LEFT JOIN LATERAL (
   SELECT cand.id, cand.privacy_mode
   FROM saved_locations cand
   WHERE cand.user_id = p.user_id
     AND cand.latitude IS NOT NULL AND cand.longitude IS NOT NULL
     AND abs(cand.latitude) <= 90 AND abs(cand.longitude) <= 180
   ORDER BY coalesce(cand.id = d.saved_location_id, false) DESC,
     (cand.privacy_mode <> 'private') DESC,
     cand.created_at ASC, cand.id ASC
   LIMIT 1
 ) sl ON true
 LEFT JOIN saved_location_group_permissions slgp ON slgp.saved_location_id=sl.id AND slgp.group_id=s.group_id
 WHERE p.id=participant), false)
$$;
