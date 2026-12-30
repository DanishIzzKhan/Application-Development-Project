-- ADP-231: Notes and photo for "Minor issue" at handover.
--
-- O5 Start rental already saves the handover condition (Good / Minor
-- issue) in vehicle_condition_checks with stage 'pickup', but only the
-- condition word. Now, for a Minor issue, the owner also writes what is
-- wrong and can add a photo, the same as O6 at return. O6 then shows
-- "At handover: ..." so the owner can compare before and after, and the
-- customer is not blamed for damage that was already there.
--
-- owner_start_rental is NOT changed. O5 calls this small function right
-- after the rental starts, to add the notes and photo to the pickup check.
--
-- Run this whole file once in Supabase -> SQL Editor.
-- Safe to run again: it replaces the function.

CREATE OR REPLACE FUNCTION public.owner_save_pickup_issue(
    p_rental_id  text,
    p_notes      text,
    p_photo_path text DEFAULT NULL
)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
    check_id vehicle_condition_checks.id%TYPE;
BEGIN
    IF NOT public.is_owner() THEN
        RAISE EXCEPTION 'Only the shop owner can do this.';
    END IF;

    IF coalesce(trim(p_notes), '') = '' THEN
        RAISE EXCEPTION 'Describe the issue.';
    END IF;

    -- The newest handover check of this rental (made by owner_start_rental).
    SELECT c.id INTO check_id
      FROM vehicle_condition_checks c
     WHERE c.rental_id = p_rental_id
       AND c.stage = 'pickup'
     ORDER BY c.recorded_at DESC NULLS LAST
     LIMIT 1;

    IF check_id IS NULL THEN
        RAISE EXCEPTION 'Start the rental first.';
    END IF;

    UPDATE vehicle_condition_checks
       SET notes     = left(trim(p_notes), 500),
           photo_url = coalesce(p_photo_path, photo_url)
     WHERE id = check_id;
END;
$$;

REVOKE ALL ON FUNCTION public.owner_save_pickup_issue(text, text, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.owner_save_pickup_issue(text, text, text) TO authenticated;
