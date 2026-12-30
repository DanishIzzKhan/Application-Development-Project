-- ADP-229: Alert the owner when a customer reports a problem.
--
-- C11 "Report a problem" saves a row in maintenance_logs with
-- log_type = 'customer_report'. Before this, nothing told the owner: they
-- only saw it if they opened O13 for that vehicle.
--
-- Now a trigger sends every owner a notification straight away
-- (shows in O8 Alerts with the blue SERVICE badge, because the type
-- contains 'issue'). It runs inside the database, so it works even when
-- the owner's app is closed, and the customer app does not change.
--
-- SECURITY DEFINER: customers are not allowed to write notifications for
-- owners (RLS), so the trigger function does it for them.
--
-- Run this whole file once in Supabase -> SQL Editor.
-- Safe to run again: it replaces the function and the trigger.

CREATE OR REPLACE FUNCTION public.notify_customer_report()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    v_vehicle  text;
    v_customer text;
    v_problem  text;
BEGIN
    IF NEW.log_type IS DISTINCT FROM 'customer_report' THEN
        RETURN NEW;
    END IF;

    -- Vehicle name, e.g. "Bicycle B02".
    SELECT coalesce(nullif(v.display_name, ''), v.type || ' ' || v.id)
      INTO v_vehicle
      FROM vehicles v
     WHERE v.id = NEW.vehicle_id;
    v_vehicle := coalesce(v_vehicle, NEW.vehicle_id::text, 'A vehicle');

    -- Who reported it.
    SELECT coalesce(nullif(u.username, ''), nullif(u.full_name, ''), 'A customer')
      INTO v_customer
      FROM users u
     WHERE u.id = NEW.reported_by;
    v_customer := coalesce(v_customer, 'A customer');

    -- What they wrote (kept short for the alert list).
    v_problem := coalesce(nullif(trim(NEW.issue_description), ''), 'No details given');
    v_problem := replace(v_problem, E'\n', '. ');
    IF length(v_problem) > 160 THEN
        v_problem := left(v_problem, 157) || '...';
    END IF;

    INSERT INTO notifications (user_id, rental_id, type, title, body)
    SELECT o.id,
           NEW.rental_id,
           'issue_report',
           v_vehicle || ': problem reported',
           v_customer || ' reported: ' || v_problem
               || CASE WHEN NEW.photo_path IS NOT NULL THEN ' (photo attached)' ELSE '' END
               || CASE WHEN NEW.rental_id IS NOT NULL
                       THEN ' (rental ' || NEW.rental_id || ')' ELSE '' END
      FROM users o
     WHERE o.role = 'owner';

    RETURN NEW;
EXCEPTION WHEN others THEN
    -- Never block the customer's report because the alert failed.
    RAISE WARNING 'notify_customer_report failed: %', SQLERRM;
    RETURN NEW;
END;
$$;

-- Only the trigger should call it.
REVOKE EXECUTE ON FUNCTION public.notify_customer_report() FROM PUBLIC, anon, authenticated;

DROP TRIGGER IF EXISTS trg_notify_customer_report ON public.maintenance_logs;
CREATE TRIGGER trg_notify_customer_report
    AFTER INSERT ON public.maintenance_logs
    FOR EACH ROW
    EXECUTE FUNCTION public.notify_customer_report();
