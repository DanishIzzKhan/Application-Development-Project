// POST { rental_id }  ->  { status: 'charged' | 'no_card' | 'nothing_to_charge' | 'failed', message? }
// Owner only. Called right after the owner ended a late rental with "Pay later":
// the pending late-charge payment is charged to the customer's saved card.
// If anything goes wrong the payment simply stays pending, so the customer can pay in the app.
// The amount comes from the database, never from the app.
// Deploy:  supabase functions deploy hitpay-charge-late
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

    const { data: me } = await admin.from('users').select('role').eq('id', user.id).maybeSingle();
    if (me?.role !== 'owner') return json({ error: 'Only the owner can charge a late fee.' }, 403);

    const { rental_id } = await req.json();
    const { data: rental } = await admin
      .from('rentals').select('id, customer_id, is_walk_in').eq('id', rental_id).maybeSingle();
    if (!rental) return json({ error: 'Rental not found.' }, 404);

    const { data: pay } = await admin
      .from('payments')
      .select('id, amount, status')
      .eq('rental_id', rental.id).eq('payment_type', 'late_block').eq('status', 'pending')
      .order('created_at', { ascending: false }).limit(1).maybeSingle();
    if (!pay) return json({ status: 'nothing_to_charge' });
    if (rental.is_walk_in || !rental.customer_id) return json({ status: 'no_card', message: 'Walk-in customer.' });

    const { data: card } = await admin
      .from('saved_cards').select('recurring_billing_id, brand, last4')
      .eq('user_id', rental.customer_id).maybeSingle();
    if (!card?.recurring_billing_id) return json({ status: 'no_card', message: 'The customer has no saved card.' });

    const body = new URLSearchParams();
    body.set('amount', Number(pay.amount).toFixed(2));
    body.set('currency', Deno.env.get('HITPAY_CURRENCY') ?? 'SGD');

    const res = await fetch(`${HITPAY_BASE}/v1/charge/recurring-billing/${card.recurring_billing_id}`, {
      method: 'POST',
      headers: hitpayHeaders(true),
      body,
    });
    const data = await res.json().catch(() => ({}));
    console.log('HitPay charge', res.status, JSON.stringify(data));

    const ok = res.ok && (data?.status === 'succeeded' || data?.status === 'completed') && data?.payment_id;
    if (!ok) {
      return json({
        status: 'failed',
        message: data?.message ?? `The card charge was not accepted (${data?.status ?? res.status}).`,
      });
    }

    // Link the HitPay charge to our pending row, then complete it like any gateway payment.
    const { error: upErr } = await admin.from('payments')
      .update({ gateway_ref: data.payment_id }).eq('id', pay.id);
    if (upErr) {
      console.error('payments update failed', upErr.message);
      return json({ status: 'failed', message: 'Charged, but could not record it. Check HitPay.' });
    }
    const { error: rpcErr } = await admin.rpc('complete_gateway_payment', {
      p_gateway_ref: data.payment_id,
      p_gateway_method: 'card',
      p_amount: Number(pay.amount),
    });
    if (rpcErr) {
      console.error('complete_gateway_payment failed', rpcErr.message);
      return json({ status: 'failed', message: 'Charged, but could not record it. Check HitPay.' });
    }

    return json({ status: 'charged', brand: card.brand, last4: card.last4 });
  } catch (e) {
    console.error(e);
    return json({ error: String(e instanceof Error ? e.message : e) }, 500);
  }
});
