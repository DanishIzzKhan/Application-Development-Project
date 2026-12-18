// POST {}  ->  { saved, brand, last4 }
// Called by the app every few seconds after the HitPay card page was opened (and when the
// Payment card screen opens). Asks HitPay whether a card is now attached to the session.
// Deploy:  supabase functions deploy hitpay-check-saved-card
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { corsHeaders, json } from '../_shared/cors.ts';
import { HITPAY_BASE, hitpayHeaders } from '../_shared/hitpay.ts';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });

  try {
    const authHeader = req.headers.get('Authorization') ?? '';
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);

    const { data: userData } = await admin.auth.getUser(authHeader.replace('Bearer ', ''));
    const user = userData?.user;
    if (!user) return json({ error: 'Please sign in again.' }, 401);

    const { data: row } = await admin
      .from('saved_cards')
      .select('recurring_billing_id, brand, last4, pending_billing_id')
      .eq('user_id', user.id).maybeSingle();
    if (!row) return json({ saved: false });

    if (row.pending_billing_id) {
      const res = await fetch(`${HITPAY_BASE}/v1/recurring-billing/${row.pending_billing_id}`, {
        headers: hitpayHeaders(),
      });
      const data = await res.json().catch(() => ({}));
      if (!res.ok) {
        console.error('HitPay recurring-billing read failed', res.status, JSON.stringify(data));
      } else {
        const card = data?.payment_method?.card;
        if (card) {
          const { error } = await admin.from('saved_cards').update({
            recurring_billing_id: row.pending_billing_id,
            pending_billing_id: null,
            brand: card.brand ?? null,
            last4: card.last4 ?? null,
            updated_at: new Date().toISOString(),
          }).eq('user_id', user.id);
          if (error) {
            console.error('saved_cards update failed', error.message);
            return json({ saved: false });
          }
          return json({ saved: true, brand: card.brand ?? null, last4: card.last4 ?? null, new_card: true });
        }
      }
    }

    // No new card yet: report the one that is already active (if any).
    return json({
      saved: !!row.recurring_billing_id,
      brand: row.brand ?? null,
      last4: row.last4 ?? null,
      new_card: false,
    });
  } catch (e) {
    console.error(e);
    return json({ error: String(e instanceof Error ? e.message : e) }, 500);
  }
});
