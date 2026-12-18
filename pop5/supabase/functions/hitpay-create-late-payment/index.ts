// POST { payment_id }  ->  { url, payment_request_id }
// Customer pays a PENDING late charge (payments.payment_type = 'late_block') online.
// Same HitPay setup as hitpay-create-payment. The API key never leaves the server.
// Deploy:  supabase functions deploy hitpay-create-late-payment
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { corsHeaders, json } from '../_shared/cors.ts';
import { HITPAY_BASE, hitpayHeaders } from '../_shared/hitpay.ts';

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });

  try {
    const authHeader = req.headers.get('Authorization') ?? '';
    const url = Deno.env.get('SUPABASE_URL')!;
    const anon = Deno.env.get('SUPABASE_ANON_KEY')!;
    const service = Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!;

    const admin = createClient(url, service);
    const userClient = createClient(url, anon, {
      global: { headers: { Authorization: authHeader } },
    });

    const { data: userData } = await admin.auth.getUser(authHeader.replace('Bearer ', ''));
    const user = userData?.user;
    if (!user) return json({ error: 'Please sign in again.' }, 401);

    const { payment_id } = await req.json();

    // RLS: a customer can only read payments of their own rentals.
    const { data: pay } = await userClient
      .from('payments')
      .select('id, rental_id, amount, status, payment_type')
      .eq('id', payment_id)
      .maybeSingle();
    if (!pay) return json({ error: 'Payment not found.' }, 404);
    if (pay.payment_type !== 'late_block') return json({ error: 'This is not a late charge.' }, 409);
    if (pay.status !== 'pending') return json({ error: 'This late charge is already settled.' }, 409);

    const { data: profile } = await admin
      .from('users').select('full_name, email').eq('id', user.id).maybeSingle();

    const body = new URLSearchParams();
    body.set('amount', Number(pay.amount).toFixed(2));
    body.set('currency', Deno.env.get('HITPAY_CURRENCY') ?? 'SGD');
    body.set('reference_number', `late-${pay.id}`);
    body.set('purpose', `ISYGEAR late charge ${pay.rental_id}`);
    if (profile?.email) body.set('email', profile.email);
    if (profile?.full_name) body.set('name', profile.full_name);
    const redirect = Deno.env.get('HITPAY_REDIRECT_URL');
    if (redirect) body.set('redirect_url', redirect);

    const override = (Deno.env.get('HITPAY_PAYMENT_METHODS') ?? '')
      .split(',').map((s) => s.trim()).filter(Boolean);
    for (const m of override) body.append('payment_methods[]', m);

    const res = await fetch(`${HITPAY_BASE}/v1/payment-requests`, {
      method: 'POST',
      headers: hitpayHeaders(true),
      body,
    });
    const data = await res.json().catch(() => ({}));
    if (!res.ok || !data?.id || !data?.url) {
      console.error('HitPay create failed', res.status, JSON.stringify(data));
      return json({ error: data?.message ?? 'HitPay could not create the payment.', details: data }, 502);
    }

    // Remember the HitPay request on the pending row: the webhook (or the check function)
    // finds the payment by gateway_ref and completes it.
    const { error: upErr } = await admin.from('payments')
      .update({ gateway_ref: data.id }).eq('id', pay.id);
    if (upErr) {
      console.error('payments update failed', upErr.message);
      return json({ error: 'Could not save the payment.' }, 500);
    }

    return json({ url: data.url, payment_request_id: data.id });
  } catch (e) {
    console.error(e);
    return json({ error: String(e instanceof Error ? e.message : e) }, 500);
  }
});
