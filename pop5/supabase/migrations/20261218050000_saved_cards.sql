-- Saved payment card (HitPay recurring billing) so a late charge can be charged
-- automatically when the owner ends the rental.
-- The app never stores card numbers: HitPay keeps the card. We only keep HitPay's
-- recurring-billing id plus the brand and last 4 digits to show "Visa •••• 4242".
-- Only the Edge Functions (service role) write this table.

CREATE TABLE IF NOT EXISTS public.saved_cards (
    user_id              uuid PRIMARY KEY REFERENCES public.users(id) ON DELETE CASCADE,
    recurring_billing_id text,            -- the card that is active
    brand                text,
    last4                text,
    pending_billing_id   text,            -- a new card being added (replaces the active one once saved)
    updated_at           timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.saved_cards ENABLE ROW LEVEL SECURITY;

DROP POLICY IF EXISTS saved_cards_select_own ON public.saved_cards;
CREATE POLICY saved_cards_select_own ON public.saved_cards
    FOR SELECT TO authenticated
    USING (user_id = auth.uid());

-- No insert/update/delete policy for customers: only the service role can change it.
-- The recurring_billing_id is never needed by the app, so hide it from customers.
REVOKE ALL ON public.saved_cards FROM anon, authenticated;
GRANT SELECT (user_id, brand, last4, updated_at) ON public.saved_cards TO authenticated;
