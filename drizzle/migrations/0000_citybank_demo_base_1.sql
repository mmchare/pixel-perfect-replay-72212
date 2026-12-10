CREATE TYPE public.app_role AS ENUM ('client', 'compliance_officer', 'admin');
CREATE TYPE public.kyc_status AS ENUM ('pending', 'in_review', 'verified', 'rejected', 'review', 'approved');
CREATE TYPE public.wallet_currency AS ENUM ('CAD', 'EUR', 'USD');
CREATE TABLE public.profiles (
id UUID PRIMARY KEY REFERENCES auth.users(id) ON DELETE CASCADE,
email TEXT NOT NULL,
full_name TEXT,
country TEXT,
kyc_status public.kyc_status NOT NULL DEFAULT 'pending',
created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE ON public.profiles TO authenticated;
GRANT ALL ON public.profiles TO service_role;
ALTER TABLE public.profiles ENABLE ROW LEVEL SECURITY;
CREATE TABLE public.user_roles (
id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
role public.app_role NOT NULL,
created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
UNIQUE (user_id, role)
);
GRANT SELECT ON public.user_roles TO authenticated;
GRANT ALL ON public.user_roles TO service_role;
ALTER TABLE public.user_roles ENABLE ROW LEVEL SECURITY;
CREATE OR REPLACE FUNCTION public.has_role(_user_id UUID, _role public.app_role)
RETURNS BOOLEAN
LANGUAGE SQL
STABLE
SECURITY DEFINER
SET search_path = public
AS $$
SELECT EXISTS (
SELECT 1 FROM public.user_roles
WHERE user_id = _user_id AND role = _role
)
$$;
CREATE TABLE public.wallets (
id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
currency public.wallet_currency NOT NULL,
balance NUMERIC(20, 2) NOT NULL DEFAULT 0,
label TEXT,
is_primary BOOLEAN NOT NULL DEFAULT false,
created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
updated_at TIMESTAMPTZ NOT NULL DEFAULT now(),
UNIQUE (user_id, currency)
);
GRANT SELECT, INSERT, UPDATE ON public.wallets TO authenticated;
GRANT ALL ON public.wallets TO service_role;
ALTER TABLE public.wallets ENABLE ROW LEVEL SECURITY;
CREATE TABLE public.audit_logs (
id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
actor_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
action TEXT NOT NULL,
entity_type TEXT,
entity_id UUID,
metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT ON public.audit_logs TO authenticated;
GRANT ALL ON public.audit_logs TO service_role;
ALTER TABLE public.audit_logs ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users view own profile" ON public.profiles FOR SELECT TO authenticated
USING (auth.uid() = id OR public.has_role(auth.uid(), 'compliance_officer') OR public.has_role(auth.uid(), 'admin'));
CREATE POLICY "Users update own profile" ON public.profiles FOR UPDATE TO authenticated
USING (auth.uid() = id) WITH CHECK (auth.uid() = id);
CREATE POLICY "Users insert own profile" ON public.profiles FOR INSERT TO authenticated
WITH CHECK (auth.uid() = id);
CREATE POLICY "Users view own roles" ON public.user_roles FOR SELECT TO authenticated
USING (auth.uid() = user_id OR public.has_role(auth.uid(), 'admin'));
CREATE POLICY "Users view own wallets" ON public.wallets FOR SELECT TO authenticated
USING (auth.uid() = user_id OR public.has_role(auth.uid(), 'compliance_officer') OR public.has_role(auth.uid(), 'admin'));
CREATE POLICY "Users update own wallets" ON public.wallets FOR UPDATE TO authenticated
USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
CREATE POLICY "Users insert own wallets" ON public.wallets FOR INSERT TO authenticated
WITH CHECK (auth.uid() = user_id);
CREATE POLICY "Compliance and admin can view audit" ON public.audit_logs FOR SELECT TO authenticated
USING (public.has_role(auth.uid(), 'compliance_officer') OR public.has_role(auth.uid(), 'admin') OR auth.uid() = actor_id);
CREATE POLICY "Authenticated can insert audit" ON public.audit_logs FOR INSERT TO authenticated
WITH CHECK (auth.uid() = actor_id);
CREATE OR REPLACE FUNCTION public.touch_updated_at()
RETURNS TRIGGER LANGUAGE plpgsql SET search_path = public AS $$
BEGIN NEW.updated_at = now(); RETURN NEW; END;
$$;
CREATE TRIGGER profiles_touch BEFORE UPDATE ON public.profiles FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at();
CREATE TRIGGER wallets_touch BEFORE UPDATE ON public.wallets FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at();
REVOKE EXECUTE ON FUNCTION public.has_role(UUID, public.app_role) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.has_role(UUID, public.app_role) TO authenticated, service_role;
REVOKE EXECUTE ON FUNCTION public.touch_updated_at() FROM PUBLIC, anon, authenticated;
CREATE TYPE public.card_tier AS ENUM ('standard', 'gold_plus');
CREATE TYPE public.card_status AS ENUM ('active', 'blocked', 'expired');
CREATE TABLE public.cards (
id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
holder_name TEXT NOT NULL,
brand TEXT NOT NULL DEFAULT 'Valtis Visa',
card_number TEXT NOT NULL,
cvv TEXT NOT NULL,
expiry_month SMALLINT NOT NULL,
expiry_year SMALLINT NOT NULL,
tier public.card_tier NOT NULL DEFAULT 'standard',
status public.card_status NOT NULL DEFAULT 'active',
created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.cards TO authenticated;
GRANT ALL ON public.cards TO service_role;
ALTER TABLE public.cards ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Users view own cards" ON public.cards
FOR SELECT TO authenticated
USING (auth.uid() = user_id OR public.has_role(auth.uid(), 'admin') OR public.has_role(auth.uid(), 'compliance_officer'));
CREATE POLICY "Admins update cards" ON public.cards
FOR UPDATE TO authenticated
USING (public.has_role(auth.uid(), 'admin'))
WITH CHECK (public.has_role(auth.uid(), 'admin'));
CREATE TRIGGER cards_touch_updated_at
BEFORE UPDATE ON public.cards
FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at();
CREATE OR REPLACE FUNCTION public.generate_card_for_user(_user_id uuid, _holder_name text, _tier card_tier DEFAULT 'standard'::card_tier)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v_id UUID; v_number TEXT; v_cvv TEXT; v_exp DATE;
BEGIN
v_number := '4' || lpad((floor(random() * 1e15))::bigint::text, 15, '0');
v_cvv := lpad((floor(random() * 1000))::int::text, 3, '0');
v_exp := (now() + interval '4 years')::date;
INSERT INTO public.cards (user_id, holder_name, card_number, cvv, expiry_month, expiry_year, tier, status)
VALUES (_user_id, COALESCE(NULLIF(_holder_name,''),'Valtis Client'),
v_number, v_cvv, EXTRACT(MONTH FROM v_exp)::smallint, EXTRACT(YEAR FROM v_exp)::smallint,
_tier, 'blocked')
RETURNING id INTO v_id;
RETURN v_id;
END; $$;
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path = public
AS $$
DECLARE
v_full_name TEXT;
BEGIN
v_full_name := COALESCE(NEW.raw_user_meta_data->>'full_name', '');
INSERT INTO public.profiles (id, email, full_name, country)
VALUES (NEW.id, NEW.email, v_full_name, COALESCE(NEW.raw_user_meta_data->>'country', 'CA'));
INSERT INTO public.user_roles (user_id, role) VALUES (NEW.id, 'client');
INSERT INTO public.wallets (user_id, currency, balance, label, is_primary)
VALUES
(NEW.id, 'CAD', 250000.00, 'Compte Principal', true),
(NEW.id, 'EUR', 180000.00, 'Compte Europe', false);
PERFORM public.generate_card_for_user(NEW.id, COALESCE(NULLIF(v_full_name, ''), split_part(NEW.email, '@', 1)), 'standard');
INSERT INTO public.audit_logs (actor_id, action, entity_type, entity_id, metadata)
VALUES (NEW.id, 'user.signup', 'user', NEW.id, jsonb_build_object('email', NEW.email));
RETURN NEW;
END;
$$;
REVOKE EXECUTE ON FUNCTION public.handle_new_user() FROM PUBLIC, anon, authenticated;
CREATE TRIGGER on_auth_user_created
AFTER INSERT ON auth.users
FOR EACH ROW EXECUTE FUNCTION public.handle_new_user();
CREATE OR REPLACE FUNCTION public.user_total_cad(_user_id UUID)
RETURNS NUMERIC LANGUAGE sql STABLE SECURITY DEFINER SET search_path = public
AS $$
SELECT COALESCE(SUM(balance * CASE currency WHEN 'CAD' THEN 1 WHEN 'EUR' THEN 1.48 WHEN 'USD' THEN 1.36 ELSE 1 END), 0)
FROM public.wallets WHERE user_id = _user_id;
$$;
CREATE OR REPLACE FUNCTION public.admin_set_card_tier(_card_id UUID, _tier public.card_tier)
RETURNS public.cards LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE v_card public.cards; v_total NUMERIC;
BEGIN
IF NOT public.has_role(auth.uid(), 'admin') THEN RAISE EXCEPTION 'Accès refusé : rôle administrateur requis'; END IF;
SELECT * INTO v_card FROM public.cards WHERE id = _card_id;
IF NOT FOUND THEN RAISE EXCEPTION 'Carte introuvable'; END IF;
IF _tier = 'gold_plus' THEN
v_total := public.user_total_cad(v_card.user_id);
IF v_total < 500000 THEN
RAISE EXCEPTION 'Solde insuffisant pour Gold Plus (minimum 500 000 CAD, actuel : %)', round(v_total, 2);
END IF;
END IF;
UPDATE public.cards SET tier = _tier WHERE id = _card_id RETURNING * INTO v_card;
INSERT INTO public.audit_logs (actor_id, action, entity_type, entity_id, metadata)
VALUES (auth.uid(), 'card.tier_changed', 'card', _card_id, jsonb_build_object('new_tier', _tier, 'user_id', v_card.user_id));
RETURN v_card;
END;
$$;
CREATE OR REPLACE FUNCTION public.admin_set_card_status(_card_id UUID, _status public.card_status)
RETURNS public.cards LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
DECLARE v_card public.cards;
BEGIN
IF NOT public.has_role(auth.uid(), 'admin') THEN RAISE EXCEPTION 'Accès refusé : rôle administrateur requis'; END IF;
UPDATE public.cards SET status = _status WHERE id = _card_id RETURNING * INTO v_card;
IF NOT FOUND THEN RAISE EXCEPTION 'Carte introuvable'; END IF;
INSERT INTO public.audit_logs (actor_id, action, entity_type, entity_id, metadata)
VALUES (auth.uid(), 'card.status_changed', 'card', _card_id, jsonb_build_object('new_status', _status));
RETURN v_card;
END;
$$;
CREATE OR REPLACE FUNCTION public.claim_admin_if_none()
RETURNS BOOLEAN LANGUAGE plpgsql SECURITY DEFINER SET search_path = public
AS $$
BEGIN
IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentification requise'; END IF;
IF EXISTS (SELECT 1 FROM public.user_roles WHERE role = 'admin') THEN RAISE EXCEPTION 'Un administrateur existe déjà'; END IF;
INSERT INTO public.user_roles (user_id, role) VALUES (auth.uid(), 'admin') ON CONFLICT (user_id, role) DO NOTHING;
INSERT INTO public.audit_logs (actor_id, action, entity_type, entity_id, metadata)
VALUES (auth.uid(), 'admin.bootstrap', 'user', auth.uid(), '{}'::jsonb);
RETURN TRUE;
END;
$$;
REVOKE ALL ON FUNCTION public.generate_card_for_user(UUID, TEXT, public.card_tier) FROM PUBLIC, anon, authenticated;
REVOKE ALL ON FUNCTION public.user_total_cad(UUID) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_set_card_tier(UUID, public.card_tier) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.admin_set_card_status(UUID, public.card_status) FROM PUBLIC, anon;
REVOKE ALL ON FUNCTION public.claim_admin_if_none() FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.user_total_cad(UUID) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_set_card_tier(UUID, public.card_tier) TO authenticated;
GRANT EXECUTE ON FUNCTION public.admin_set_card_status(UUID, public.card_status) TO authenticated;
GRANT EXECUTE ON FUNCTION public.claim_admin_if_none() TO authenticated;
CREATE OR REPLACE FUNCTION public.card_history(_card_id uuid)
RETURNS TABLE(id uuid, action text, metadata jsonb, actor_id uuid, actor_email text, created_at timestamptz)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path = public
AS $$
DECLARE v_owner uuid;
BEGIN
SELECT user_id INTO v_owner FROM public.cards WHERE id = _card_id;
IF v_owner IS NULL THEN RAISE EXCEPTION 'Carte introuvable'; END IF;
IF v_owner <> auth.uid() AND NOT public.has_role(auth.uid(), 'admin') AND NOT public.has_role(auth.uid(), 'compliance_officer') THEN
RAISE EXCEPTION 'Accès refusé';
END IF;
RETURN QUERY
SELECT a.id, a.action, a.metadata, a.actor_id, p.email, a.created_at
FROM public.audit_logs a LEFT JOIN public.profiles p ON p.id = a.actor_id
WHERE a.entity_type = 'card' AND a.entity_id = _card_id
ORDER BY a.created_at DESC;
END;
$$;
GRANT EXECUTE ON FUNCTION public.card_history(uuid) TO authenticated;
CREATE TABLE IF NOT EXISTS public.notifications (
id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
user_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
type TEXT NOT NULL,
title TEXT NOT NULL,
body TEXT,
metadata JSONB NOT NULL DEFAULT '{}'::jsonb,
read_at TIMESTAMPTZ,
created_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS notifications_user_idx ON public.notifications(user_id, created_at DESC);
GRANT SELECT, UPDATE ON public.notifications TO authenticated;
GRANT ALL ON public.notifications TO service_role;
ALTER TABLE public.notifications ENABLE ROW LEVEL SECURITY;
CREATE POLICY "users read own notifications" ON public.notifications
FOR SELECT TO authenticated USING (auth.uid() = user_id);
CREATE POLICY "users update own notifications" ON public.notifications
FOR UPDATE TO authenticated USING (auth.uid() = user_id) WITH CHECK (auth.uid() = user_id);
CREATE TYPE public.transfer_status AS ENUM ('verifying','blocked','success','failed','cancelled');
CREATE TABLE IF NOT EXISTS public.transfers (
id UUID PRIMARY KEY DEFAULT gen_random_uuid(),
sender_id UUID NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
from_wallet_id UUID NOT NULL REFERENCES public.wallets(id) ON DELETE RESTRICT,
recipient_identifier TEXT NOT NULL,
recipient_user_id UUID REFERENCES auth.users(id) ON DELETE SET NULL,
recipient_wallet_id UUID REFERENCES public.wallets(id) ON DELETE SET NULL,
amount NUMERIC(18,2) NOT NULL CHECK (amount > 0),
currency TEXT NOT NULL,
reference TEXT,
status public.transfer_status NOT NULL DEFAULT 'verifying',
progress SMALLINT NOT NULL DEFAULT 0,
current_step TEXT,
block_reason TEXT,
created_at TIMESTAMPTZ NOT NULL DEFAULT now(),
updated_at TIMESTAMPTZ NOT NULL DEFAULT now()
);
CREATE INDEX IF NOT EXISTS transfers_sender_idx ON public.transfers(sender_id, created_at DESC);
CREATE INDEX IF NOT EXISTS transfers_recipient_idx ON public.transfers(recipient_user_id, created_at DESC);
GRANT SELECT, INSERT, UPDATE ON public.transfers TO authenticated;
GRANT ALL ON public.transfers TO service_role;
ALTER TABLE public.transfers ENABLE ROW LEVEL SECURITY;
CREATE POLICY "parties read transfers" ON public.transfers
FOR SELECT TO authenticated USING (
auth.uid() = sender_id OR auth.uid() = recipient_user_id
OR public.has_role(auth.uid(),'admin') OR public.has_role(auth.uid(),'compliance_officer')
);
CREATE TRIGGER transfers_touch BEFORE UPDATE ON public.transfers
FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at();