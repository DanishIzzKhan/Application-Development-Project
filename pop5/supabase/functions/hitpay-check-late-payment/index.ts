// POST { payment_id }  ->  { paid }
// Called by the app every few seconds after the HitPay page was opened. Asks HitPay directly,
// so it also works if the webhook is slow. Completes the payment with complete_gateway_payment.
// Deploy:  supabase functions deploy hitpay-check-late-payment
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
    if (!userData?.user) return json({ error: 'Please sign in again.' }, 401);

    const { payment_id } = await req.json();
    const { data: pay } = await userClient
      .from('payments')
      .select('id, status, gateway_ref, payment_type')
      .eq('id', payment_id)
      .maybeSingle();
    if (!pay || pay.payment_type !== 'late_block') return json({ error: 'Payment not found.' }, 404);
    if (pay.status === 'completed') return json({ paid: true });
    if (!pay.gateway_ref) return json({ paid: false });

    const res = await fetch(`${HITPAY_BASE}/v1/payment-requests/${pay.gateway_ref}`, {
      headers: hitpayHeaders(),
    });
    const data = await res.json().catch(() => ({}));
    if (!res.ok) {
      console.error('HitPay status failed', res.status, JSON.stringify(data));
      return json({ paid: false });
    }

    if (data.status === 'completed') {
      const hitpayType = data.payments?.[0]?.payment_type as string | undefined;
      const { data: result, error } = await admin.rpc('complete_gateway_payment', {
        p_gateway_ref: pay.gateway_ref,
        p_gateway_method: hitpayType ?? '',
        p_amount: Number(data.amount),
      });
      if (error) {
        console.error('complete_gateway_payment failed', error.message);
        return json({ paid: false });
      }
      return json({ paid: result === 'completed' || result === 'already_completed' });
    }
    return json({ paid: false });
  } catch (e) {
    console.error(e);
    return json({ error: String(e instanceof Error ? e.message : e) }, 500);
  }
});
