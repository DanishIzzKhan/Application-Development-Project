-- ADP-215: Overdue rental alert.
--
-- Every minute, find rentals that are still active after their end time
-- and send ONE "overdue" notification per rental:
--   - to every owner (shows in O8 Alerts), unless the owner turned off
--     "Overdue rentals" in O16 Settings (shop_settings.notify_overdue)
--   - to the customer (shows in C13 Notifications), if it is an app booking
--     (walk-ins have no app, so only the owner is told)
--
-- Run this whole file once in Supabase -> SQL Editor.
-- Safe to run again: it replaces the function and the scheduled job.

CREATE OR REPLACE FUNCTION public.notify_overdue_rentals()
RETURNS integer
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    r record;
    owner_on boolean;
    sent integer := 0;
BEGIN
    -- O16 switch. Read as JSON so this still works if the column is missing
    -- (missing or null = on, the same default as the O16 screen).
    SELECT coalesce((to_jsonb(s) ->> 'notify_overdue')::boolean, true)
      INTO owner_on
      FROM shop_settings s
     WHERE s.id = 1;
    owner_on := coalesce(owner_on, true);

    FOR r IN
        SELECT re.id,
               re.customer_id,
               re.is_walk_in,
               re.scheduled_end_time,
               coalesce(nullif(v.display_name, ''), v.type || ' ' || v.id, re.vehicle_id::text)
                   AS vehicle_name,
               coalesce(nullif(re.walk_in_name, ''), u.full_name, u.username, 'Customer')
                   AS customer_name
          FROM rentals re
          LEFT JOIN vehicles v ON v.id = re.vehicle_id
          LEFT JOIN users u ON u.id = re.customer_id
         WHERE re.status = 'active'
           AND re.actual_end_time IS NULL          -- not returned yet
           AND re.scheduled_end_time < now()       -- past the end time
    LOOP
        -- Owner alert (one per rental per owner).
        IF owner_on THEN
            INSERT INTO notifications (user_id, rental_id, type, title, body)
            SELECT o.id,
                   r.id,
                   'overdue',
                   r.vehicle_name || ' is overdue',
                   r.customer_name || ' has not returned ' || r.vehicle_name
                       || '. It was due back at '
                       || to_char(r.scheduled_end_time AT TIME ZONE 'Asia/Kuala_Lumpur', 'HH12:MI am')
                       || ' (rental ' || r.id || ').'
              FROM users o
             WHERE o.role = 'owner'
               AND NOT EXISTS (
                   SELECT 1 FROM notifications n
                    WHERE n.user_id = o.id
                      AND n.rental_id = r.id
                      AND n.type = 'overdue');
            sent := sent + 1;
        END IF;

        -- Customer reminder (app bookings only, once per rental).
        IF r.customer_id IS NOT NULL AND NOT coalesce(r.is_walk_in, false) THEN
            INSERT INTO notifications (user_id, rental_id, type, title, body)
            SELECT r.customer_id,
                   r.id,
                   'overdue',
                   'Your rental is overdue',
                   'Please return ' || r.vehicle_name
                       || ' to the shop now. Late charges apply after the grace period.'
             WHERE NOT EXISTS (
                   SELECT 1 FROM notifications n
                    WHERE n.user_id = r.customer_id
                      AND n.rental_id = r.id
                      AND n.type = 'overdue');
        END IF;
    END LOOP;

    RETURN sent;
END;
$$;

-- Only the scheduler (and the database owner) may run it, not app users.
REVOKE ALL ON FUNCTION public.notify_overdue_rentals() FROM PUBLIC, anon, authenticated;

-- Run every minute, like expire-unpaid-bookings.
SELECT cron.unschedule(jobid) FROM cron.job WHERE jobname = 'notify-overdue-rentals';
SELECT cron.schedule('notify-overdue-rentals', '* * * * *',
                     'select public.notify_overdue_rentals()');
