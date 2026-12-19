// POST { customer_id, mode: 'anonymize' | 'delete' }  ->  { ok: true }
// Owner only. Two ways to remove a customer:
//   anonymize : erase the personal data (name, email, phone, IC photos, saved card,
//               notifications) and block the login. Rentals and payments stay as
//               "Deleted customer", so the shop's records and totals still add up.
//   delete    : erase everything about the customer, including rentals, payments and receipts.
// Refuses while the customer has an unfinished rental or an unpaid late charge.
// Deploy:  supabase functions deploy owner-delete-customer
import { createClient } from 'https://esm.sh/@supabase/supabase-js@2';
import { corsHeaders, json } from '../_shared/cors.ts';

const OPEN_STATUSES = ['pending_payment', 'ready', 'checked_in', 'active'];
const BUCKETS = ['ic-documents', 'report-photos', 'avatars'];

Deno.serve(async (req) => {
  if (req.method === 'OPTIONS') return new Response('ok', { headers: corsHeaders });

  try {
    const admin = createClient(Deno.env.get('SUPABASE_URL')!, Deno.env.get('SUPABASE_SERVICE_ROLE_KEY')!);

    // 1) The caller must be the owner.
    const token = (req.headers.get('Authorization') ?? '').replace('Bearer ', '');
    const { data: auth } = await admin.auth.getUser(token);
    const caller = auth?.user;
    if (!caller) return json({ error: 'Please sign in again.' }, 401);
    const { data: me } = await admin.from('users').select('role').eq('id', caller.id).maybeSingle();
    if (me?.role !== 'owner') return json({ error: 'Only the owner can delete a customer.' }, 403);

    // 2) The target must be a customer.
    const { customer_id, mode } = await req.json();
    if (!customer_id || (mode !== 'anonymize' && mode !== 'delete')) {
      return json({ error: 'Missing customer or mode.' }, 400);
    }
    const { data: cust } = await admin
      .from('users').select('id, role, username, full_name').eq('id', customer_id).maybeSingle();
    if (!cust) return json({ error: 'Customer not found.' }, 404);
    if (cust.role !== 'customer') return json({ error: 'Only customer accounts can be deleted here.' }, 400);

    // 3) Safety checks.
    const { data: rentals } = await admin
      .from('rentals').select('id, status').eq('customer_id', customer_id);
    const rentalIds = (rentals ?? []).map((r) => r.id as string);
    if ((rentals ?? []).some((r) => OPEN_STATUSES.includes(r.status as string))) {
      return json({ error: 'This customer has a booking or rental in progress. Finish or cancel it first.' }, 409);
    }
    if (rentalIds.length > 0) {
      const { data: owing } = await admin
        .from('payments').select('id, payment_type')
        .in('rental_id', rentalIds).eq('status', 'pending');
      if ((owing ?? []).some((p) => String(p.payment_type ?? '').startsWith('late'))) {
        return json({ error: 'This customer has an unpaid late charge. Collect or waive it first.' }, 409);
      }
    }

    // 4) Remove their files (IC photos, issue photos, avatar). Missing folders are fine.
    for (const bucket of BUCKETS) {
      try {
        const { data: files } = await admin.storage.from(bucket).list(customer_id, { limit: 1000 });
        const paths = (files ?? []).map((f) => `${customer_id}/${f.name}`);
        if (paths.length > 0) await admin.storage.from(bucket).remove(paths);
      } catch (e) {
        console.warn('storage cleanup', bucket, String(e));
      }
    }

    const label = cust.username ?? cust.full_name ?? 'customer';

    if (mode === 'anonymize') {
      const short = String(customer_id).replace(/-/g, '').slice(0, 8);
      await admin.from('saved_cards').delete().eq('user_id', customer_id);
      await admin.from('notifications').delete().eq('user_id', customer_id);
      const { error: upErr } = await admin.from('users').update({
        full_name: 'Deleted customer',
        username: `deleted_${short}`,
        email: `deleted-${short}@deleted.invalid`,
        phone: null,
        ic_front_path: null,
        ic_back_path: null,
        avatar_url: null,
        fcm_token: null,
      }).eq('id', customer_id);
      if (upErr) {
        console.error('anonymize update', upErr.message);
        return json({ error: 'Could not erase the customer data.' }, 500);
      }
      // Block the login for good and free the email address.
      const { error: banErr } = await admin.auth.admin.updateUserById(customer_id, {
        email: `deleted-${short}@deleted.invalid`,
        ban_duration: '876000h',
        user_metadata: {},
      });
      if (banErr) console.error('ban failed', banErr.message);
    } else {
      const { error: purgeErr } = await admin.rpc('purge_rows', {
        p_tbl: 'public.users',
        p_where: `id = '${String(customer_id).replace(/'/g, '')}'`,
      });
      if (purgeErr) {
        console.error('purge failed', purgeErr.message);
        return json({ error: 'Could not delete the data: ' + purgeErr.message }, 500);
      }
      const { error: delErr } = await admin.auth.admin.deleteUser(customer_id);
      if (delErr) console.error('auth delete failed', delErr.message);
    }

    await admin.from('customer_deletions').insert({
      deleted_by: caller.id, customer_id, customer_label: label, mode,
    });
    return json({ ok: true });
  } catch (e) {
    console.error(e);
    return json({ error: String(e instanceof Error ? e.message : e) }, 500);
  }
});
