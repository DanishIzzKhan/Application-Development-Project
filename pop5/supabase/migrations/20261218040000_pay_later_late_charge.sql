-- PAY LATER for late charges.
-- When a rental is returned late, the owner can choose "Pay later" on the
-- Collect payment screen. The late charge becomes a PENDING payment on the
-- customer's account. The customer pays it in the app (HitPay) or the owner
-- confirms cash. Until it is paid the customer cannot make a new booking.
-- Safe to run more than once.

CREATE OR REPLACE FUNCTION public.owner_end_rental(
    p_rental_id      text,
    p_return_time    timestamptz DEFAULT NULL,
    p_condition      text        DEFAULT 'Good',
    p_issue_note     text        DEFAULT NULL,
    p_issue_photo    text        DEFAULT NULL,
    p_waive          boolean     DEFAULT false,
    p_payment_method text        DEFAULT NULL
)
RETURNS json
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    r              rentals%ROWTYPE;
    late_price     numeric;
    t_return       timestamptz;
    late_min       integer;
    late_blocks    integer := 0;
    owed_blocks    integer;
    charged_blocks integer;
    refund_blocks  integer;
    extra_blocks   integer;
    auto_pay       payments%ROWTYPE;
    note           text := nullif(trim(coalesce(p_issue_note, '')), '');
    cond           text := coalesce(p_condition, 'Good');
BEGIN
    IF NOT public.is_owner() THEN
        RAISE EXCEPTION 'Only the shop owner can do this.';
    END IF;

    SELECT * INTO r FROM rentals WHERE id = p_rental_id FOR UPDATE;
    IF NOT FOUND THEN
        RAISE EXCEPTION 'Booking not found.';
    END IF;
    IF r.status <> 'active' THEN
        RAISE EXCEPTION 'This rental is not active.';
    END IF;

    -- ---- return time ----
    t_return := coalesce(p_return_time, r.actual_end_time, now());
    IF t_return < r.actual_start_time THEN
        RAISE EXCEPTION 'The return time is before the rental started.';
    END IF;
    IF t_return > now() + interval '1 minute' THEN
        RAISE EXCEPTION 'The return time is in the future.';
    END IF;

    -- ---- condition ----
    IF cond NOT IN ('Good', 'Minor issue', 'Damaged') THEN
        RAISE EXCEPTION 'Unknown vehicle condition.';
    END IF;
    IF cond <> 'Good' AND note IS NULL THEN
        RAISE EXCEPTION 'Describe the issue.';
    END IF;

    -- ---- late charge ----
    -- The vehicle's late price, locked in by owner_start_rental.
    -- Older rentals started before this change may still hold the shop rate
    -- (0 if never set): then fall back to the vehicle's normal price.
    late_price := CASE WHEN r.late_rate_at_booking > 0
                       THEN r.late_rate_at_booking
                       ELSE r.rate_per_block_at_booking END;

    late_min := floor(extract(epoch FROM (t_return - r.scheduled_end_time)) / 60);
    IF late_min > r.grace_minutes_at_booking THEN
        -- No upper limit: one more block for every started 20 minutes.
        late_blocks := ceil((late_min - r.grace_minutes_at_booking) / 20.0)::integer;
    END IF;

    owed_blocks    := CASE WHEN p_waive THEN 0 ELSE late_blocks END;
    charged_blocks := CASE WHEN r.is_walk_in THEN 0 ELSE r.late_blocks_charged END;
    refund_blocks  := greatest(0, charged_blocks - owed_blocks);
    extra_blocks   := greatest(0, owed_blocks - charged_blocks);

    -- Late blocks not auto-charged: collected now at the counter (O6b).
    IF extra_blocks > 0 THEN
        IF p_payment_method IS NULL THEN
            RAISE EXCEPTION 'Collect the late charge first.';
        END IF;
        IF p_payment_method NOT IN ('Cash', 'TnG', 'Bank QR', 'Card', 'Pay later') THEN
            RAISE EXCEPTION 'Unknown payment method.';
        END IF;
        IF p_payment_method = 'Pay later' THEN
            -- Charge to the customer's account: a PENDING payment. The customer
            -- pays it in the app (HitPay); the owner can also confirm cash later.
            IF r.is_walk_in OR r.customer_id IS NULL THEN
                RAISE EXCEPTION 'Walk-in customers have no account. Collect the late charge now.';
            END IF;
            INSERT INTO payments (rental_id, amount, payment_method, payment_type,
                                  status, is_auto)
            VALUES (r.id, extra_blocks * late_price, 'Cash', 'late_block',
                    'pending', false);
            BEGIN
                INSERT INTO notifications (user_id, rental_id, type, title, body)
                VALUES (r.customer_id, r.id, 'payment', 'Late charge to pay',
                        'Your rental was returned late. Please pay RM '
                        || to_char(extra_blocks * late_price, 'FM999990.00')
                        || ' in the app. You can book again once it is paid.');
            EXCEPTION WHEN OTHERS THEN
                NULL; -- a notification problem must never stop the rental from ending
            END;
        ELSE
            INSERT INTO payments (rental_id, amount, payment_method, payment_type,
                                  status, is_auto, confirmed_by, paid_at)
            VALUES (r.id, extra_blocks * late_price, p_payment_method, 'late_block',
                    'completed', false, auth.uid(), now());
        END IF;
    END IF;

    -- Auto-charged too much (waived, or return time corrected): record the
    -- refund. The card refund itself is done by the payment gateway later.
    IF refund_blocks > 0 THEN
        SELECT * INTO auto_pay FROM payments
         WHERE rental_id = r.id AND payment_type = 'late_block'
           AND is_auto AND status = 'completed'
         ORDER BY created_at DESC LIMIT 1;
        INSERT INTO payments (rental_id, amount, payment_method, payment_type,
                              status, is_auto, confirmed_by, paid_at, refund_of)
        VALUES (r.id, refund_blocks * late_price,
                coalesce(auto_pay.payment_method, 'Card'), 'late_block',
                'refunded', false, auth.uid(), now(), auto_pay.id);
    END IF;

    -- ---- condition at return + issue for the maintenance list ----
    INSERT INTO vehicle_condition_checks (rental_id, stage, condition, notes, photo_url)
    VALUES (r.id, 'return', cond, note, p_issue_photo);

    IF cond <> 'Good' THEN
        INSERT INTO maintenance_logs (vehicle_id, reported_by, rental_id, log_type,
                                      issue_description, status, photo_path)
        VALUES (r.vehicle_id, auth.uid(), r.id, 'service',
                'Found at return (' || cond || '): ' || note, 'pending', p_issue_photo);
    END IF;

    -- ---- finish ----
    UPDATE rentals
       SET status              = 'completed',
           actual_end_time     = t_return,
           auto_charge_stopped = true
     WHERE id = r.id;

    -- Damaged -> out of service until fixed. Ride time is added to the vehicle.
    UPDATE vehicles
       SET status           = CASE WHEN cond = 'Damaged' THEN 'Maintenance' ELSE 'Available' END,
           total_ride_hours = total_ride_hours
                              + greatest(0, extract(epoch FROM (t_return - r.actual_start_time)) / 3600.0),
           reported_issues  = reported_issues + CASE WHEN cond <> 'Good' THEN 1 ELSE 0 END
     WHERE id = r.vehicle_id;

    RETURN json_build_object(
        'rental_id',        r.id,
        'return_time',      t_return,
        'late_minutes',     greatest(late_min, 0),
        'late_blocks',      late_blocks,
        'late_price',       late_price,
        'waived',           p_waive,
        'charged_blocks',   charged_blocks,
        'collected_amount', extra_blocks * late_price,
        'refund_amount',    refund_blocks * late_price,
        'rental_amount',    r.total_amount,
        'condition',        cond
    );
END;
$$;


-- ---------------------------------------------------------------
-- A customer with an unpaid late charge cannot make a new booking.
-- ---------------------------------------------------------------
CREATE OR REPLACE FUNCTION public.block_booking_if_unpaid_late()
RETURNS trigger
LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE
    cust uuid := coalesce(NEW.customer_id, auth.uid());
    due  numeric;
BEGIN
    IF coalesce(NEW.is_walk_in, false) OR cust IS NULL THEN
        RETURN NEW;
    END IF;
    SELECT coalesce(sum(p.amount), 0) INTO due
      FROM payments p JOIN rentals r ON r.id = p.rental_id
     WHERE r.customer_id = cust
       AND p.payment_type = 'late_block'
       AND p.status = 'pending';
    IF due > 0 THEN
        RAISE EXCEPTION 'You have an unpaid late charge of RM %. Please pay it on the home screen before booking again.',
            to_char(due, 'FM999990.00');
    END IF;
    RETURN NEW;
END;
$$;

DROP TRIGGER IF EXISTS trg_block_booking_if_unpaid_late ON public.rentals;
CREATE TRIGGER trg_block_booking_if_unpaid_late
    BEFORE INSERT ON public.rentals
    FOR EACH ROW EXECUTE FUNCTION public.block_booking_if_unpaid_late();

REVOKE ALL ON FUNCTION public.owner_end_rental(text, timestamptz, text, text, text, boolean, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.owner_end_rental(text, timestamptz, text, text, text, boolean, text) TO authenticated;
