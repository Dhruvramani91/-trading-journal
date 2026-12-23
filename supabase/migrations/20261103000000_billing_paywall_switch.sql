-- The paywall is paused by default. Change this single row to restore billing.
create table if not exists public.billing_settings (
  singleton boolean primary key default true check (singleton),
  paywall_enabled boolean not null default false
);
alter table public.billing_settings enable row level security;
revoke all on public.billing_settings from public, anon, authenticated;
grant all on public.billing_settings to service_role;
insert into public.billing_settings (singleton, paywall_enabled) values (true, false)
on conflict (singleton) do nothing;

create or replace function public.billing_paywall_enabled()
returns boolean language sql stable security definer set search_path = ''
as $$
  select coalesce((select paywall_enabled from public.billing_settings where singleton), true);
$$;
revoke all on function public.billing_paywall_enabled() from public;
grant execute on function public.billing_paywall_enabled() to anon, authenticated, service_role;

create or replace function public.current_user_has_billing_entitlement()
returns boolean language sql stable security definer set search_path = ''
as $$
  select auth.uid() is not null and (
    not public.billing_paywall_enabled()
    or exists (
      select 1 from public.billing_legacy_access as legacy where legacy.user_id = auth.uid()
    ) or exists (
      select 1 from public.billing_subscriptions as subscription
      where subscription.user_id = auth.uid() and (
        (subscription.status = 'active'
          and subscription.current_end is not null
          and subscription.current_end > floor(extract(epoch from statement_timestamp()))::bigint)
        or (subscription.plan_key = 'monthly' and subscription.status = 'authenticated'
          and subscription.trial_days = 7 and subscription.trial_claimed_at is not null
          and subscription.charge_at is not null
          and subscription.charge_at > floor(extract(epoch from statement_timestamp()))::bigint)
        or (subscription.status = 'cancelled' and subscription.cancel_at_cycle_end
          and subscription.current_end is not null
          and subscription.current_end > floor(extract(epoch from statement_timestamp()))::bigint)
        or (subscription.status = 'cancelled' and subscription.plan_key = 'monthly'
          and subscription.trial_days = 7 and subscription.trial_claimed_at is not null
          and subscription.current_start is null and subscription.current_end is null
          and subscription.charge_at is not null
          and subscription.charge_at > floor(extract(epoch from statement_timestamp()))::bigint)
      )
    )
  );
$$;
revoke all on function public.current_user_has_billing_entitlement() from public, anon;
grant execute on function public.current_user_has_billing_entitlement() to authenticated;
notify pgrst, 'reload schema';
