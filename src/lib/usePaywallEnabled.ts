import { useEffect, useState } from 'react';
import { supabase } from '@/lib/supabase';

/** Null until the server confirms the setting; never assume free access on error. */
export function usePaywallEnabled() {
  const [enabled, setEnabled] = useState<boolean | null>(null);
  useEffect(() => {
    let active = true;
    if (!supabase) return;
    const refresh = () => {
      void supabase!.rpc('billing_paywall_enabled').then(({ data, error }) => {
        if (active) setEnabled(error ? null : data === true);
      }, () => { if (active) setEnabled(null); });
    };
    refresh();
    window.addEventListener('focus', refresh);
    return () => { active = false; window.removeEventListener('focus', refresh); };
  }, []);
  return enabled;
}
