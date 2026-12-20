-- ===============================================================
-- GPS Route History, Fixed Geofencing, Simulator RPC & Lost Signal
-- Covers: ADP-14, ADP-15, ADP-61, ADP-63, ADP-64, ADP-65, ADP-66, ADP-68, ADP-69
-- ===============================================================

-- 1. Route history table (rentals.id is text: 'RNT-xxxxx')
CREATE TABLE IF NOT EXISTS public.rental_locations (
    id             bigserial PRIMARY KEY,
    rental_id      text NOT NULL REFERENCES public.rentals(id) ON DELETE CASCADE,
    lat            double precision NOT NULL,
    lng            double precision NOT NULL,
    distance_m     double precision,
    geofence_state text NOT NULL DEFAULT 'inside'
                   CHECK (geofence_state IN ('inside', 'near', 'outside')),
    is_simulated   boolean NOT NULL DEFAULT false,
    recorded_at    timestamptz NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_rental_locations_route
    ON public.rental_locations (rental_id, recorded_at ASC, id ASC);

ALTER TABLE public.rental_locations ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS rental_locations_select_own_or_owner ON public.rental_locations;
CREATE POLICY rental_locations_select_own_or_owner ON public.rental_locations
    FOR SELECT TO authenticated
    USING (
        public.is_owner()
        OR EXISTS (
            SELECT 1 FROM public.rentals r
             WHERE r.id = rental_locations.rental_id
               AND r.customer_id = (SELECT auth.uid())
        )
    );

-- Writes go through SECURITY DEFINER RPCs only (same pattern as notifications).
REVOKE INSERT, UPDATE, DELETE ON public.rental_locations FROM anon, authenticated;
GRANT SELECT ON public.rental_locations TO authenticated;

-- 2. Corrected Haversine distance helper (meters)
CREATE OR REPLACE FUNCTION public._haversine_m(
    lat1 double precision, lng1 double precision,
    lat2 double precision, lng2 double precision
)
RETURNS double precision
LANGUAGE sql IMMUTABLE
AS $$
    SELECT 2 * 6371000.0 * asin(sqrt(least(1.0, greatest(0.0,
        power(sin(radians(lat2 - lat1) / 2.0), 2)
      + cos(radians(lat1)) * cos(radians(lat2))
      * power(sin(radians(lng2 - lng1) / 2.0), 2)
    ))));
$$;

-- 3. Shared internal recorder used by customer GPS AND simulator
CREATE OR REPLACE FUNCTION public._record_rental_location(
    p_rental_id    text,
    p_lat          double precision,
    p_lng          double precision,
    p_is_simulated boolean DEFAULT false
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    r            rentals%ROWTYPE;
    s            shop_settings%ROWTYPE;
    v_title      text;
    v_dist       double precision;
    v_state      text;
    v_prev_lat   double precision;
    v_prev_lng   double precision;
    v_prev_state text;
    v_step_m     double precision;
    v_warn_buf   double precision := 100.0;
    v_notify_geo boolean := true;
    v_is_walk_in boolean := false;
BEGIN
    IF p_lat IS NULL OR p_lng IS NULL
       OR p_lat NOT BETWEEN -90 AND 90 OR p_lng NOT BETWEEN -180 AND 180 THEN
        RAISE EXCEPTION 'Invalid position.';
    END IF;

    SELECT * INTO r FROM public.rentals WHERE id = p_rental_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking not found.';
    END IF;

    IF r.status NOT IN ('checked_in', 'active') OR r.actual_end_time IS NOT NULL THEN
        RETURN jsonb_build_object('status', 'stopped');
    END IF;

    SELECT * INTO s FROM public.shop_settings WHERE id = 1;
    v_notify_geo := coalesce((to_jsonb(s) ->> 'notify_geofence')::boolean, true);
    v_is_walk_in := coalesce(r.is_walk_in, false);

    SELECT coalesce(nullif(v.display_name, ''), v.type || ' ' || v.id, r.vehicle_id::text)
      INTO v_title
      FROM public.vehicles v
     WHERE v.id = r.vehicle_id;
    v_title := coalesce(v_title, r.vehicle_id::text);

    -- Distance from geofence center (fixed: * instead of -)
    v_dist := public._haversine_m(s.geofence_lat, s.geofence_lng, p_lat, p_lng);

    v_state := CASE
        WHEN v_dist > s.geofence_radius_meters
            THEN 'outside'
        WHEN v_dist > greatest(0.0, s.geofence_radius_meters - v_warn_buf)
            THEN 'near'
        ELSE 'inside'
    END;

    -- Read previous point for transition checks & trip distance
    SELECT rl.lat, rl.lng, rl.geofence_state
      INTO v_prev_lat, v_prev_lng, v_prev_state
      FROM public.rental_locations rl
     WHERE rl.rental_id = r.id
     ORDER BY rl.recorded_at DESC, rl.id DESC
     LIMIT 1;

    -- Log breadcrumb (ADP-14, ADP-64)
    INSERT INTO public.rental_locations
        (rental_id, lat, lng, distance_m, geofence_state, is_simulated)
    VALUES
        (r.id, p_lat, p_lng, round(v_dist::numeric, 1)::double precision, v_state, p_is_simulated);

    -- Increment rentals.distance_km (ignore tiny GPS jitter < 5m or jumps > 2km)
    IF v_prev_lat IS NOT NULL THEN
        v_step_m := public._haversine_m(v_prev_lat, v_prev_lng, p_lat, p_lng);
        IF v_step_m BETWEEN 5 AND 2000 THEN
            UPDATE public.rentals
               SET distance_km = coalesce(distance_km, 0) + (v_step_m / 1000.0)
             WHERE id = r.id;
        END IF;
    END IF;

    -- Update live marker position on vehicles (ADP-62)
    UPDATE public.vehicles
       SET lat = p_lat,
           lng = p_lng,
           location_updated_at = now()
     WHERE id = r.vehicle_id;

    -- ADP-68: Boundary warning to customer when entering the near-edge band
    IF v_state = 'near'
       AND coalesce(v_prev_state, 'inside') = 'inside'
       AND r.customer_id IS NOT NULL
       AND NOT v_is_walk_in THEN
        INSERT INTO public.notifications (user_id, rental_id, type, title, body)
        VALUES (
            r.customer_id,
            r.id,
            'geofence_warning',
            'Near the park boundary',
            'You are about ' || round(greatest(0.0, s.geofence_radius_meters - v_dist))
                || ' m from the edge of the allowed area. Please turn back.'
        );
    END IF;

    -- ADP-66 / ADP-68: Out-of-park alert (instant on transition, then max once per 10 min)
    IF v_state = 'outside'
       AND (
           v_prev_state IS DISTINCT FROM 'outside'
           OR NOT EXISTS (
               SELECT 1 FROM public.notifications n
                WHERE n.rental_id = r.id
                  AND n.type = 'geofence'
                  AND n.created_at > now() - interval '10 minutes'
           )
       ) THEN
        IF v_notify_geo THEN
            INSERT INTO public.notifications (user_id, rental_id, type, title, body)
            SELECT o.id,
                   r.id,
                   'geofence',
                   v_title || ' left the allowed area',
                   'The vehicle is about ' || round(v_dist)
                       || ' m from the centre (limit ' || round(s.geofence_radius_meters)
                       || ' m, rental ' || r.id || ').'
              FROM public.users o
             WHERE o.role = 'owner';
        END IF;

        IF r.customer_id IS NOT NULL AND NOT v_is_walk_in THEN
            INSERT INTO public.notifications (user_id, rental_id, type, title, body)
            VALUES (
                r.customer_id,
                r.id,
                'geofence',
                'You are outside the allowed area',
                'Please bring ' || v_title || ' back inside the park boundary now.'
            );
        END IF;
    END IF;

    RETURN jsonb_build_object(
        'status', v_state,
        'distance_m', round(v_dist),
        'radius_m', round(s.geofence_radius_meters)
    );
END;
$$;

REVOKE ALL ON FUNCTION public._record_rental_location(text, double precision, double precision, boolean)
    FROM PUBLIC, anon, authenticated;

-- 4. Public RPC called by LocationReporter (ADP-61)
CREATE OR REPLACE FUNCTION public.report_my_location(
    p_rental_id text,
    p_lat       double precision,
    p_lng       double precision
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    r rentals%ROWTYPE;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Not logged in.';
    END IF;

    SELECT * INTO r FROM public.rentals WHERE id = p_rental_id;
    IF NOT FOUND OR r.customer_id IS DISTINCT FROM auth.uid() THEN
        RAISE EXCEPTION 'Booking not found.';
    END IF;

    RETURN public._record_rental_location(p_rental_id, p_lat, p_lng, false);
END;
$$;

GRANT EXECUTE ON FUNCTION public.report_my_location(text, double precision, double precision)
    TO authenticated;

-- 5. Simulator RPC callable by the owner OR the booking's customer (ADP-63)
CREATE OR REPLACE FUNCTION public.simulate_rental_location(
    p_rental_id text,
    p_lat       double precision,
    p_lng       double precision
)
RETURNS jsonb
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    r rentals%ROWTYPE;
BEGIN
    IF auth.uid() IS NULL THEN
        RAISE EXCEPTION 'Not logged in.';
    END IF;

    SELECT * INTO r FROM public.rentals WHERE id = p_rental_id;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking not found.';
    END IF;

    IF NOT (public.is_owner() OR r.customer_id = auth.uid()) THEN
        RAISE EXCEPTION 'Not allowed.';
    END IF;

    RETURN public._record_rental_location(p_rental_id, p_lat, p_lng, true);
END;
$$;

GRANT EXECUTE ON FUNCTION public.simulate_rental_location(text, double precision, double precision)
    TO authenticated;

-- 6. Lost location signal cron job (ADP-69) — mirrors notify_overdue_rentals()
CREATE OR REPLACE FUNCTION public.notify_lost_gps_signals()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    r    record;
    sent integer := 0;
BEGIN
    FOR r IN
        SELECT re.id,
               coalesce(nullif(v.display_name, ''), v.type || ' ' || v.id, re.vehicle_id::text)
                   AS vehicle_name,
               coalesce(nullif(re.walk_in_name, ''), u.full_name, u.username, 'Customer')
                   AS customer_name,
               CASE
                   WHEN v.location_updated_at IS NOT NULL
                        AND v.location_updated_at >= coalesce(re.actual_start_time, re.scheduled_start_time)
                   THEN greatest(coalesce(lh.last_at, '-infinity'::timestamptz), v.location_updated_at)
                   ELSE coalesce(lh.last_at, re.actual_start_time, re.scheduled_start_time, now())
               END AS last_seen
          FROM public.rentals re
          LEFT JOIN public.vehicles v ON v.id = re.vehicle_id
          LEFT JOIN public.users u ON u.id = re.customer_id
          LEFT JOIN LATERAL (
              SELECT max(rl.recorded_at) AS last_at
                FROM public.rental_locations rl
               WHERE rl.rental_id = re.id
          ) lh ON true
         WHERE re.status IN ('checked_in', 'active')
           AND re.actual_end_time IS NULL
           AND coalesce((to_jsonb(re) ->> 'is_tracked')::boolean, NOT coalesce(re.is_walk_in, false))
    LOOP
        IF r.last_seen < now() - interval '2 minutes'
           AND NOT EXISTS (
               SELECT 1 FROM public.notifications n
                WHERE n.rental_id = r.id
                  AND n.type = 'location_lost'
                  AND n.created_at > r.last_seen
           ) THEN
            INSERT INTO public.notifications (user_id, rental_id, type, title, body)
            SELECT o.id,
                   r.id,
                   'location_lost',
                   r.vehicle_name || ' lost GPS signal',
                   'No location update from ' || r.customer_name
                       || ' since '
                       || to_char(r.last_seen AT TIME ZONE 'Asia/Kuala_Lumpur', 'HH12:MI am')
                       || ' (rental ' || r.id || ').'
              FROM public.users o
             WHERE o.role = 'owner';
            sent := sent + 1;
        END IF;
    END LOOP;

    RETURN sent;
END;
$$;

REVOKE ALL ON FUNCTION public.notify_lost_gps_signals() FROM PUBLIC, anon, authenticated;

SELECT cron.unschedule(jobid) FROM cron.job WHERE jobname = 'notify-lost-gps-signals';
SELECT cron.schedule('notify-lost-gps-signals', '* * * * *',
                     'select public.notify_lost_gps_signals()');

-- 7. Enable Realtime on vehicles & notifications (safe if already added)
DO $$
BEGIN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.vehicles;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;

DO $$
BEGIN
    ALTER PUBLICATION supabase_realtime ADD TABLE public.notifications;
EXCEPTION WHEN duplicate_object THEN NULL;
END $$;