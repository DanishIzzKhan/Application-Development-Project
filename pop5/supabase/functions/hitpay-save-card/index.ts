// POST {}  ->  { url }
// Customer wants to save (or replace) a card. Creates a HitPay recurring-billing session
// with save_payment_method=true and returns the HitPay page where the card is entered.
// The API key never leaves the server.
// Deploy:  supabase functions deploy hitpay-save-card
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

    const { data: profile } = await admin
      .from('users').select('full_name, email').eq('id', user.id).maybeSingle();
    const email = profile?.email ?? user.email;
    if (!email) return json({ error: 'Your account has no email address.' }, 400);

    const body = new URLSearchParams();
    body.set('name', 'ISYGEAR saved card');
    body.set('customer_email', email);
    if (profile?.full_name) body.set('customer_name', profile.full_name);
    // HitPay needs an amount to start the session (HitPay minimum is MYR 2.00). Whether the sandbox actually
    // charges it must be checked on the first test (see README).
    body.set('amount', Deno.env.get('HITPAY_SAVE_CARD_AMOUNT') ?? '2.00');
    body.set('currency', Deno.env.get('HITPAY_CURRENCY') ?? 'SGD');
    body.set('save_payment_method', 'true');
    body.append('payment_methods[]', 'card');
    body.set('reference', `card-${user.id}`);
    body.set('send_email', 'false');
    const redirect = Deno.env.get('HITPAY_REDIRECT_URL');
    if (redirect) body.set('redirect_url', redirect);

    const res = await fetch(`${HITPAY_BASE}/v1/recurring-billing`, {
      method: 'POST',
      headers: hitpayHeaders(true),
      body,
    });
    const data = await res.json().catch(() => ({}));
    if (!res.ok || !data?.id || !data?.url) {
      console.error('HitPay recurring-billing failed', res.status, JSON.stringify(data));
      return json({ error: data?.message ?? 'HitPay could not start saving the card.', details: data }, 502);
    }

    // Remember the new session. The old card (if any) stays active until the new one is attached.
    const { error } = await admin.from('saved_cards').upsert(
      { user_id: user.id, pending_billing_id: data.id, updated_at: new Date().toISOString() },
      { onConflict: 'user_id' },
    );
    if (error) {
      console.error('saved_cards upsert failed', error.message);
      return json({ error: 'Could not save the card session.' }, 500);
    }

    return json({ url: data.url });
  } catch (e) {
    console.error(e);
    return json({ error: String(e instanceof Error ? e.message : e) }, 500);
  }
});
