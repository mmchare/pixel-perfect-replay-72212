CREATE OR REPLACE FUNCTION public.admin_set_kyc_status(_user_id uuid, _status text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
BEGIN
IF NOT public.has_role(auth.uid(),'admin') THEN RAISE EXCEPTION 'Accès refusé'; END IF;
IF _status NOT IN ('pending','review','approved','rejected') THEN
RAISE EXCEPTION 'Statut KYC invalide';
END IF;
UPDATE public.profiles SET kyc_status = _status::public.kyc_status WHERE id = _user_id;
IF NOT FOUND THEN RAISE EXCEPTION 'Profil introuvable'; END IF;
IF _status = 'approved' THEN
UPDATE public.cards SET status = 'active'
WHERE user_id = _user_id AND status = 'blocked' AND tier = 'standard';
PERFORM public.notify_user(_user_id,'kyc.approved','KYC approuvé',
'Votre dossier KYC a été validé. Votre carte standard est désormais active.', '{}'::jsonb);
ELSIF _status = 'rejected' THEN
PERFORM public.notify_user(_user_id,'kyc.rejected','KYC refusé',
'Votre dossier KYC nécessite une mise à jour. Contactez votre gestionnaire.', '{}'::jsonb);
ELSIF _status = 'review' THEN
PERFORM public.notify_user(_user_id,'kyc.review','KYC en révision',
'Votre dossier KYC est en cours d''examen.', '{}'::jsonb);
END IF;
INSERT INTO public.audit_logs(actor_id,action,entity_type,entity_id,metadata)
VALUES (auth.uid(),'kyc.status_changed','user',_user_id,jsonb_build_object('new_status',_status));
END; $$;
CREATE OR REPLACE FUNCTION public.admin_adjust_wallet(_wallet_id uuid, _delta numeric, _reason text)
RETURNS numeric LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v_w public.wallets; v_new numeric;
BEGIN
IF NOT public.has_role(auth.uid(),'admin') THEN RAISE EXCEPTION 'Accès refusé'; END IF;
SELECT * INTO v_w FROM public.wallets WHERE id = _wallet_id FOR UPDATE;
IF NOT FOUND THEN RAISE EXCEPTION 'Portefeuille introuvable'; END IF;
v_new := v_w.balance + _delta;
IF v_new < 0 THEN RAISE EXCEPTION 'Solde négatif interdit (actuel %, delta %)', v_w.balance, _delta; END IF;
UPDATE public.wallets SET balance = v_new WHERE id = _wallet_id;
INSERT INTO public.audit_logs(actor_id,action,entity_type,entity_id,metadata)
VALUES (auth.uid(),'wallet.adjusted','wallet',_wallet_id,
jsonb_build_object('delta',_delta,'new_balance',v_new,'reason',_reason));
PERFORM public.notify_user(v_w.user_id,
CASE WHEN _delta >= 0 THEN 'wallet.credited' ELSE 'wallet.debited' END,
CASE WHEN _delta >= 0 THEN 'Crédit appliqué' ELSE 'Débit appliqué' END,
'Ajustement de ' || _delta::text || ' ' || v_w.currency || COALESCE(' — ' || _reason,''),
jsonb_build_object('wallet_id',_wallet_id,'delta',_delta,'reason',_reason));
RETURN v_new;
END; $$;
CREATE OR REPLACE FUNCTION public.admin_set_role(_user_id uuid, _role app_role, _grant boolean)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v_admin_count int;
BEGIN
IF NOT public.has_role(auth.uid(),'admin') THEN RAISE EXCEPTION 'Accès refusé'; END IF;
IF _grant THEN
INSERT INTO public.user_roles(user_id,role) VALUES (_user_id,_role)
ON CONFLICT (user_id,role) DO NOTHING;
ELSE
IF _role = 'admin' THEN
SELECT count(*) INTO v_admin_count FROM public.user_roles WHERE role='admin';
IF v_admin_count <= 1 AND EXISTS (SELECT 1 FROM public.user_roles WHERE user_id=_user_id AND role='admin') THEN
RAISE EXCEPTION 'Impossible de retirer le dernier administrateur';
END IF;
END IF;
DELETE FROM public.user_roles WHERE user_id=_user_id AND role=_role;
END IF;
INSERT INTO public.audit_logs(actor_id,action,entity_type,entity_id,metadata)
VALUES (auth.uid(),'role.changed','user',_user_id,jsonb_build_object('role',_role,'grant',_grant));
PERFORM public.notify_user(_user_id,'role.changed',
CASE WHEN _grant THEN 'Privilèges élevés' ELSE 'Privilèges modifiés' END,
CASE WHEN _grant THEN 'Rôle ' || _role::text || ' attribué.' ELSE 'Rôle ' || _role::text || ' retiré.' END,
'{}'::jsonb);
END; $$;
CREATE OR REPLACE FUNCTION public.update_transfer_progress(_id uuid, _progress smallint, _step text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
BEGIN
UPDATE public.transfers SET progress = _progress, current_step = _step
WHERE id = _id AND (sender_id = auth.uid() OR public.has_role(auth.uid(),'admin'));
END; $$;
CREATE OR REPLACE FUNCTION public.block_transfer(_id uuid, _reason text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v_t public.transfers;
BEGIN
UPDATE public.transfers SET status='blocked', block_reason=_reason, progress=63, current_step='edd'
WHERE id = _id AND (sender_id = auth.uid() OR public.has_role(auth.uid(),'admin'))
RETURNING * INTO v_t;
IF NOT FOUND THEN RAISE EXCEPTION 'Transfert introuvable'; END IF;
PERFORM public.notify_user(v_t.sender_id,'transfer.blocked','Transfert suspendu (63%)',
'Le contrôle EDD a bloqué votre virement. ' || COALESCE(_reason,''),
jsonb_build_object('transfer_id',_id));
IF v_t.recipient_user_id IS NOT NULL THEN
PERFORM public.notify_user(v_t.recipient_user_id,'transfer.blocked_incoming','Transfert entrant bloqué',
'Un virement à votre attention a été suspendu par la conformité.',
jsonb_build_object('transfer_id',_id));
END IF;
END; $$;
CREATE OR REPLACE FUNCTION public.admin_user_wallets(_user_id uuid)
RETURNS TABLE(id uuid, currency text, balance numeric, label text, is_primary boolean)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public' AS $$
BEGIN
IF NOT public.has_role(auth.uid(),'admin') THEN RAISE EXCEPTION 'Accès refusé'; END IF;
RETURN QUERY SELECT w.id, w.currency::text, w.balance, w.label, w.is_primary FROM public.wallets w WHERE w.user_id = _user_id ORDER BY w.is_primary DESC;
END; $$;
ALTER TABLE public.transfers
ADD COLUMN IF NOT EXISTS recipient_progress smallint NOT NULL DEFAULT 0,
ADD COLUMN IF NOT EXISTS recipient_status text NOT NULL DEFAULT 'pending',
ADD COLUMN IF NOT EXISTS recipient_block_reason text,
ADD COLUMN IF NOT EXISTS required_documents jsonb NOT NULL DEFAULT '[]'::jsonb,
ADD COLUMN IF NOT EXISTS submitted_documents jsonb NOT NULL DEFAULT '[]'::jsonb,
ADD COLUMN IF NOT EXISTS recipient_current_step text DEFAULT 'auth',
ADD COLUMN IF NOT EXISTS purpose text,
ADD COLUMN IF NOT EXISTS purpose_required_documents jsonb NOT NULL DEFAULT '[]'::jsonb,
ADD COLUMN IF NOT EXISTS purpose_submitted_documents jsonb NOT NULL DEFAULT '[]'::jsonb;
CREATE OR REPLACE FUNCTION public.admin_clear_recipient_block(_transfer_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_t public.transfers;
BEGIN
IF NOT public.has_role(auth.uid(),'admin') THEN RAISE EXCEPTION 'Accès refusé'; END IF;
UPDATE public.transfers
SET recipient_status='ok', recipient_progress=100, recipient_block_reason=NULL
WHERE id = _transfer_id
RETURNING * INTO v_t;
IF NOT FOUND THEN RAISE EXCEPTION 'Transfert introuvable'; END IF;
INSERT INTO public.audit_logs(actor_id,action,entity_type,entity_id,metadata)
VALUES (auth.uid(),'transfer.recipient_cleared','transfer',_transfer_id,'{}'::jsonb);
IF v_t.recipient_user_id IS NOT NULL THEN
PERFORM public.notify_user(v_t.recipient_user_id,'transfer.recipient_cleared',
'Conformité validée',
'La conformité côté destinataire a été validée. Le transfert peut être finalisé.',
jsonb_build_object('transfer_id',_transfer_id));
END IF;
PERFORM public.notify_user(v_t.sender_id,'transfer.recipient_cleared',
'Destinataire validé',
'La conformité du destinataire a été validée. Vous pouvez finaliser le transfert.',
jsonb_build_object('transfer_id',_transfer_id));
END; $$;
CREATE OR REPLACE FUNCTION public.complete_transfer(_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $function$
DECLARE v_t public.transfers;
BEGIN
SELECT * INTO v_t FROM public.transfers WHERE id = _id FOR UPDATE;
IF NOT FOUND THEN RAISE EXCEPTION 'Transfert introuvable'; END IF;
IF v_t.sender_id <> auth.uid() AND NOT public.has_role(auth.uid(),'admin') THEN
RAISE EXCEPTION 'Accès refusé';
END IF;
IF v_t.status = 'success' THEN RETURN; END IF;
IF v_t.recipient_user_id IS NOT NULL AND v_t.recipient_status NOT IN ('ok') THEN
RAISE EXCEPTION 'Conformité destinataire non validée (%).', v_t.recipient_status;
END IF;
UPDATE public.wallets SET balance = balance - v_t.amount WHERE id = v_t.from_wallet_id;
IF v_t.recipient_wallet_id IS NOT NULL THEN
UPDATE public.wallets SET balance = balance + v_t.amount WHERE id = v_t.recipient_wallet_id;
END IF;
UPDATE public.transfers SET status='success', progress=100, current_step='confirm', block_reason=NULL WHERE id = _id;
PERFORM public.notify_user(v_t.sender_id,'transfer.success','Transfert confirmé',
'Votre virement de ' || v_t.amount::text || ' ' || v_t.currency || ' vers ' || v_t.recipient_identifier || ' est confirmé.',
jsonb_build_object('transfer_id',_id));
IF v_t.recipient_user_id IS NOT NULL THEN
PERFORM public.notify_user(v_t.recipient_user_id,'transfer.received','Fonds reçus',
'Vous avez reçu ' || v_t.amount::text || ' ' || v_t.currency || '.',
jsonb_build_object('transfer_id',_id));
END IF;
END; $function$;
ALTER PUBLICATION supabase_realtime ADD TABLE public.transfers;
CREATE OR REPLACE FUNCTION public.admin_set_card_tier(_card_id uuid, _tier card_tier)
RETURNS cards LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $function$
DECLARE v_card public.cards; v_total NUMERIC;
BEGIN
IF NOT public.has_role(auth.uid(), 'admin') THEN RAISE EXCEPTION 'Accès refusé : rôle administrateur requis'; END IF;
SELECT * INTO v_card FROM public.cards WHERE id = _card_id;
IF NOT FOUND THEN RAISE EXCEPTION 'Carte introuvable'; END IF;
IF _tier = 'gold_plus' THEN
v_total := public.user_total_cad(v_card.user_id);
IF v_total < 10000000 THEN
RAISE EXCEPTION 'Solde insuffisant pour Gold Plus (minimum 10 000 000 CAD, actuel : %)', round(v_total, 2);
END IF;
END IF;
UPDATE public.cards SET tier = _tier WHERE id = _card_id RETURNING * INTO v_card;
INSERT INTO public.audit_logs (actor_id, action, entity_type, entity_id, metadata)
VALUES (auth.uid(), 'card.tier_changed', 'card', _card_id, jsonb_build_object('new_tier', _tier, 'user_id', v_card.user_id));
RETURN v_card;
END;
$function$;
CREATE OR REPLACE FUNCTION public.recipient_submit_documents(_transfer_id uuid, _documents jsonb)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $function$
DECLARE
v_t public.transfers; v_admin uuid;
v_required_codes text[]; v_submitted_codes text[]; v_missing text[];
BEGIN
SELECT * INTO v_t FROM public.transfers WHERE id = _transfer_id;
IF NOT FOUND THEN RAISE EXCEPTION 'Transfert introuvable'; END IF;
IF v_t.recipient_user_id <> auth.uid() THEN RAISE EXCEPTION 'Accès refusé'; END IF;
SELECT array_agg(d->>'code') INTO v_required_codes
FROM jsonb_array_elements(COALESCE(v_t.required_documents,'[]'::jsonb)) d;
SELECT array_agg(d->>'code') INTO v_submitted_codes
FROM jsonb_array_elements(COALESCE(_documents,'[]'::jsonb)) d
WHERE length(COALESCE(d->>'reference','')) > 2;
SELECT array_agg(c) INTO v_missing
FROM unnest(COALESCE(v_required_codes,'{}')) c
WHERE c <> ALL (COALESCE(v_submitted_codes,'{}'));
IF array_length(v_missing,1) > 0 THEN
RAISE EXCEPTION 'Dossier incomplet : % document(s) manquant(s).', array_length(v_missing,1);
END IF;
UPDATE public.transfers
SET submitted_documents = COALESCE(_documents,'[]'::jsonb),
recipient_status = 'documents_review',
recipient_progress = 63,
recipient_block_reason = 'Dossier complet reçu — en attente de validation manuelle par la conformité Valtis (blocage maintenu à 63%).'
WHERE id = _transfer_id;
INSERT INTO public.audit_logs(actor_id,action,entity_type,entity_id,metadata)
VALUES (auth.uid(),'transfer.recipient_docs_submitted','transfer',_transfer_id,
jsonb_build_object('documents',_documents));
FOR v_admin IN SELECT user_id FROM public.user_roles WHERE role='admin' LOOP
PERFORM public.notify_user(v_admin,'transfer.recipient_docs_submitted',
'Documents conformité reçus',
'Un destinataire a soumis un dossier complet à valider.',
jsonb_build_object('transfer_id',_transfer_id));
END LOOP;
END; $function$;
CREATE OR REPLACE FUNCTION public.handle_new_user()
RETURNS trigger LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $function$
DECLARE v_full_name TEXT;
BEGIN
v_full_name := COALESCE(NEW.raw_user_meta_data->>'full_name', '');
INSERT INTO public.profiles (id, email, full_name, country)
VALUES (NEW.id, NEW.email, v_full_name, COALESCE(NEW.raw_user_meta_data->>'country', 'CA'));
INSERT INTO public.user_roles (user_id, role) VALUES (NEW.id, 'client');
INSERT INTO public.wallets (user_id, currency, balance, label, is_primary)
VALUES
(NEW.id, 'CAD', 0, 'Compte Principal', true),
(NEW.id, 'EUR', 0, 'Compte Europe', false);
PERFORM public.generate_card_for_user(NEW.id, COALESCE(NULLIF(v_full_name, ''), split_part(NEW.email, '@', 1)), 'standard');
INSERT INTO public.audit_logs (actor_id, action, entity_type, entity_id, metadata)
VALUES (NEW.id, 'user.signup', 'user', NEW.id, jsonb_build_object('email', NEW.email));
RETURN NEW;
END;
$function$;
ALTER TABLE public.profiles
ADD COLUMN IF NOT EXISTS kyc_document_url TEXT,
ADD COLUMN IF NOT EXISTS kyc_document_type TEXT,
ADD COLUMN IF NOT EXISTS kyc_document_number TEXT;
CREATE OR REPLACE FUNCTION public.submit_kyc(_full_name text, _country text, _doc_type text, _doc_number text, _doc_url text DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $function$
DECLARE v_admin uuid; v_email text;
BEGIN
IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentification requise'; END IF;
IF _doc_url IS NULL OR length(_doc_url) < 5 THEN
RAISE EXCEPTION 'Pièce d''identité requise (upload du document)';
END IF;
UPDATE public.profiles
SET full_name = COALESCE(NULLIF(_full_name,''), full_name),
country = COALESCE(NULLIF(_country,''), country),
kyc_status = 'review',
kyc_document_type = _doc_type,
kyc_document_number = _doc_number,
kyc_document_url = _doc_url
WHERE id = auth.uid()
RETURNING email INTO v_email;
INSERT INTO public.audit_logs(actor_id,action,entity_type,entity_id,metadata)
VALUES (auth.uid(),'kyc.submitted','user',auth.uid(),
jsonb_build_object('doc_type',_doc_type,'doc_number',_doc_number,'doc_url',_doc_url));
FOR v_admin IN SELECT user_id FROM public.user_roles WHERE role='admin' LOOP
PERFORM public.notify_user(v_admin,'kyc.submitted',
'Nouveau dossier KYC à valider',
COALESCE(v_email,'client') || ' a soumis son dossier KYC avec pièce d''identité.',
jsonb_build_object('user_id',auth.uid()));
END LOOP;
END; $function$;
CREATE POLICY "kyc own upload" ON storage.objects
FOR INSERT TO authenticated
WITH CHECK (bucket_id = 'kyc-documents' AND (storage.foldername(name))[1] = auth.uid()::text);
CREATE POLICY "kyc own read" ON storage.objects
FOR SELECT TO authenticated
USING (bucket_id = 'kyc-documents' AND ((storage.foldername(name))[1] = auth.uid()::text OR public.has_role(auth.uid(),'admin')));
CREATE POLICY "kyc own update" ON storage.objects
FOR UPDATE TO authenticated
USING (bucket_id = 'kyc-documents' AND (storage.foldername(name))[1] = auth.uid()::text);
CREATE OR REPLACE FUNCTION public.admin_list_clients()
RETURNS TABLE(user_id uuid, email text, full_name text, kyc_status text, kyc_document_url text, kyc_document_type text, kyc_document_number text, total_cad numeric, card_id uuid, card_tier card_tier, card_status card_status, card_last4 text, is_admin boolean, is_compliance boolean)
LANGUAGE plpgsql STABLE SECURITY DEFINER SET search_path TO 'public' AS $function$
BEGIN
IF NOT public.has_role(auth.uid(),'admin') THEN RAISE EXCEPTION 'Accès refusé'; END IF;
RETURN QUERY
SELECT p.id, p.email, p.full_name, p.kyc_status::text,
p.kyc_document_url, p.kyc_document_type, p.kyc_document_number,
public.user_total_cad(p.id),
c.id, c.tier, c.status, RIGHT(c.card_number,4),
public.has_role(p.id,'admin'),
public.has_role(p.id,'compliance_officer')
FROM public.profiles p
LEFT JOIN LATERAL (SELECT * FROM public.cards ca WHERE ca.user_id = p.id ORDER BY ca.created_at ASC LIMIT 1) c ON true
ORDER BY p.created_at DESC;
END; $function$;
CREATE OR REPLACE FUNCTION public.apply_ai_recipient_block(_transfer_id uuid, _reason text, _required jsonb)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v_t public.transfers;
BEGIN
SELECT * INTO v_t FROM public.transfers WHERE id = _transfer_id;
IF NOT FOUND THEN RAISE EXCEPTION 'Transfert introuvable'; END IF;
IF v_t.sender_id <> auth.uid() AND NOT public.has_role(auth.uid(),'admin') THEN
RAISE EXCEPTION 'Acces refuse';
END IF;
IF v_t.recipient_user_id IS NULL THEN RETURN; END IF;
IF _required IS NULL OR jsonb_array_length(_required) = 0 THEN RETURN; END IF;
UPDATE public.transfers
SET recipient_status = 'documents_required',
recipient_progress = 63,
recipient_block_reason = _reason,
required_documents = COALESCE(required_documents, '[]'::jsonb) || _required
WHERE id = _transfer_id;
INSERT INTO public.audit_logs(actor_id, action, entity_type, entity_id, metadata)
VALUES (auth.uid(), 'transfer.ai_recipient_block', 'transfer', _transfer_id,
jsonb_build_object('reason', _reason, 'required_documents', _required, 'purpose', v_t.purpose));
PERFORM public.notify_user(
v_t.recipient_user_id,
'transfer.incoming_blocked',
'Action requise — transfert entrant bloque a 63%',
COALESCE(_reason, 'Documents de conformite requis') ||
' Merci de deposer les justificatifs demandes (PDF) depuis votre tableau de bord Valtis.',
jsonb_build_object('transfer_id', _transfer_id, 'required_documents', _required),
true
);
END; $$;
CREATE OR REPLACE FUNCTION public.compute_required_documents(_amount_cad numeric)
RETURNS jsonb LANGUAGE plpgsql IMMUTABLE SET search_path TO 'public' AS $function$
BEGIN
IF _amount_cad >= 1000000 THEN
RETURN jsonb_build_array(
jsonb_build_object('code','export_license','label','Licence d''exportation internationale (PDF)'),
jsonb_build_object('code','collector_card','label','Carte de collectionneur du bénéficiaire (PDF)'),
jsonb_build_object('code','certificate_of_authenticity','label','Certificat d''authenticité du bien (PDF)'),
jsonb_build_object('code','purchase_invoice','label','Facture d''achat / titre de propriété (PDF)')
);
END IF;
RETURN '[]'::jsonb;
END; $function$;
CREATE OR REPLACE FUNCTION public.edd_tier_label(_amount_cad numeric)
RETURNS text LANGUAGE sql IMMUTABLE SET search_path = public AS $$
SELECT CASE
WHEN _amount_cad >= 1000000 THEN 'Conformité documentaire requise — licence d''exportation internationale + carte de collectionneur'
ELSE 'Vérification standard'
END;
$$;
CREATE OR REPLACE FUNCTION public.cancel_transfer(_id uuid, _reason text DEFAULT NULL)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v_t public.transfers;
BEGIN
SELECT * INTO v_t FROM public.transfers WHERE id = _id FOR UPDATE;
IF NOT FOUND THEN RAISE EXCEPTION 'Transfert introuvable'; END IF;
IF v_t.sender_id <> auth.uid() AND NOT public.has_role(auth.uid(),'admin') THEN
RAISE EXCEPTION 'Accès refusé';
END IF;
IF v_t.status = 'success' THEN RAISE EXCEPTION 'Un virement confirmé ne peut plus être annulé'; END IF;
IF v_t.status = 'cancelled' THEN RETURN; END IF;
UPDATE public.transfers
SET status='cancelled',
block_reason = COALESCE(_reason, 'Annulé par le donneur d''ordre'),
recipient_status = 'cancelled',
updated_at = now()
WHERE id = _id;
PERFORM public.notify_user(v_t.sender_id,'transfer.cancelled','Virement annulé',
'Votre virement de ' || v_t.amount::text || ' ' || v_t.currency || ' vers ' || v_t.recipient_identifier || ' a été annulé.',
jsonb_build_object('transfer_id',_id), false);
IF v_t.recipient_user_id IS NOT NULL THEN
PERFORM public.notify_user(v_t.recipient_user_id,'transfer.cancelled_incoming','Virement entrant annulé',
'Un virement à votre attention a été annulé par le donneur d''ordre.',
jsonb_build_object('transfer_id',_id), false);
END IF;
INSERT INTO public.audit_logs(actor_id, action, entity_type, entity_id, metadata)
VALUES (auth.uid(), 'transfer.cancelled', 'transfer', _id, jsonb_build_object('reason', COALESCE(_reason,'sender')));
END; $$;
CREATE OR REPLACE FUNCTION public.admin_cancel_transfer(_id uuid, _reason text)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $function$
DECLARE v_t public.transfers; v_docs_pending boolean;
BEGIN
IF NOT public.has_role(auth.uid(),'admin') THEN RAISE EXCEPTION 'Accès refusé'; END IF;
IF _reason IS NULL OR length(trim(_reason)) < 3 THEN
RAISE EXCEPTION 'Une raison d''annulation est obligatoire';
END IF;
SELECT * INTO v_t FROM public.transfers WHERE id = _id FOR UPDATE;
IF NOT FOUND THEN RAISE EXCEPTION 'Transfert introuvable'; END IF;
IF v_t.status = 'cancelled' THEN RETURN; END IF;
v_docs_pending := (
v_t.recipient_status IN ('blocked','documents_required','documents_review','tier_upgrade_required','sender_purpose_block')
OR jsonb_array_length(COALESCE(v_t.purpose_required_documents,'[]'::jsonb))
> jsonb_array_length(COALESCE(v_t.purpose_submitted_documents,'[]'::jsonb))
OR jsonb_array_length(COALESCE(v_t.required_documents,'[]'::jsonb))
> jsonb_array_length(COALESCE(v_t.submitted_documents,'[]'::jsonb))
);
IF v_t.status = 'success' AND NOT v_docs_pending THEN
RAISE EXCEPTION 'Ce virement est entièrement validé : annulation impossible';
END IF;
IF v_t.status = 'success' THEN
IF v_t.recipient_wallet_id IS NOT NULL THEN
UPDATE public.wallets SET balance = balance - v_t.amount WHERE id = v_t.recipient_wallet_id;
END IF;
UPDATE public.wallets SET balance = balance + v_t.amount WHERE id = v_t.from_wallet_id;
END IF;
UPDATE public.transfers
SET status = 'cancelled', block_reason = _reason, recipient_status = 'cancelled',
recipient_block_reason = _reason, updated_at = now()
WHERE id = _id;
INSERT INTO public.audit_logs(actor_id, action, entity_type, entity_id, metadata)
VALUES (auth.uid(),'transfer.cancelled_by_admin','transfer',_id,
jsonb_build_object('reason',_reason,'previous_status',v_t.status,'amount',v_t.amount,'currency',v_t.currency));
PERFORM public.notify_user(v_t.sender_id,'transfer.cancelled_by_admin',
'Virement annulé par la conformité',
'Votre virement de ' || v_t.amount::text || ' ' || v_t.currency || ' vers ' || v_t.recipient_identifier ||
' a été annulé par la conformité. Raison : ' || _reason,
jsonb_build_object('transfer_id',_id,'reason',_reason), true);
IF v_t.recipient_user_id IS NOT NULL THEN
PERFORM public.notify_user(v_t.recipient_user_id,'transfer.cancelled_by_admin',
'Virement entrant annulé par la conformité',
'Le virement de ' || v_t.amount::text || ' ' || v_t.currency || ' à votre attention a été annulé par la conformité. Raison : ' || _reason,
jsonb_build_object('transfer_id',_id,'reason',_reason), true);
END IF;
END; $function$;
CREATE OR REPLACE FUNCTION public.notify_user(_user_id uuid, _type text, _title text, _body text, _meta jsonb DEFAULT '{}'::jsonb, _email boolean DEFAULT true)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $function$
DECLARE v_id uuid;
BEGIN
-- Démonstration isolée : notifications dans l'application uniquement, aucun e-mail externe.
INSERT INTO public.notifications(user_id,type,title,body,metadata)
VALUES (_user_id,_type,_title,_body,COALESCE(_meta,'{}'::jsonb))
RETURNING id INTO v_id;
RETURN v_id;
END; $function$;
CREATE TABLE public.support_conversations (
id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
user_id uuid NOT NULL UNIQUE REFERENCES auth.users(id) ON DELETE CASCADE,
status text NOT NULL DEFAULT 'open',
unread_by_admin boolean NOT NULL DEFAULT false,
unread_by_user boolean NOT NULL DEFAULT false,
created_at timestamptz NOT NULL DEFAULT now(),
updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT ON public.support_conversations TO authenticated;
GRANT ALL ON public.support_conversations TO service_role;
ALTER TABLE public.support_conversations ENABLE ROW LEVEL SECURITY;
CREATE POLICY "support conv read" ON public.support_conversations FOR SELECT TO authenticated
USING (user_id = (select auth.uid()) OR (select public.has_role((select auth.uid()),'admin')));
CREATE TABLE public.support_messages (
id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
conversation_id uuid NOT NULL REFERENCES public.support_conversations(id) ON DELETE CASCADE,
sender_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
sender_role text NOT NULL,
body text NOT NULL,
created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX support_messages_conv_idx ON public.support_messages(conversation_id, created_at);
CREATE INDEX support_messages_sender_idx ON public.support_messages(sender_id);
GRANT SELECT ON public.support_messages TO authenticated;
GRANT ALL ON public.support_messages TO service_role;
ALTER TABLE public.support_messages ENABLE ROW LEVEL SECURITY;
CREATE POLICY "support msg read" ON public.support_messages FOR SELECT TO authenticated
USING (conversation_id IN (SELECT id FROM public.support_conversations WHERE user_id = (select auth.uid()))
OR (select public.has_role((select auth.uid()),'admin')));
ALTER PUBLICATION supabase_realtime ADD TABLE public.support_messages;
ALTER PUBLICATION supabase_realtime ADD TABLE public.support_conversations;
CREATE OR REPLACE FUNCTION public.get_or_create_support_conversation()
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v_id uuid;
BEGIN
IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentification requise'; END IF;
SELECT id INTO v_id FROM public.support_conversations WHERE user_id = auth.uid();
IF v_id IS NULL THEN
INSERT INTO public.support_conversations(user_id) VALUES (auth.uid()) RETURNING id INTO v_id;
END IF;
RETURN v_id;
END; $$;
CREATE OR REPLACE FUNCTION public.mark_support_read(_conversation_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v_conv public.support_conversations;
BEGIN
SELECT * INTO v_conv FROM public.support_conversations WHERE id = _conversation_id;
IF NOT FOUND THEN RAISE EXCEPTION 'Conversation introuvable'; END IF;
IF v_conv.user_id = auth.uid() THEN
UPDATE public.support_conversations SET unread_by_user = false WHERE id = _conversation_id;
ELSIF public.has_role(auth.uid(),'admin') THEN
UPDATE public.support_conversations SET unread_by_admin = false WHERE id = _conversation_id;
ELSE RAISE EXCEPTION 'Acces refuse'; END IF;
END; $$;
CREATE OR REPLACE FUNCTION public.send_support_message(_conversation_id uuid, _body text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $function$
DECLARE v_conv public.support_conversations; v_role text; v_msg_id uuid; v_clean text;
BEGIN
IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentification requise'; END IF;
v_clean := btrim(_body, E' \t\r\n');
IF length(v_clean) = 0 THEN RAISE EXCEPTION 'Message vide'; END IF;
SELECT * INTO v_conv FROM public.support_conversations WHERE id = _conversation_id;
IF NOT FOUND THEN RAISE EXCEPTION 'Conversation introuvable'; END IF;
IF v_conv.user_id = auth.uid() THEN v_role := 'user';
ELSIF public.has_role(auth.uid(), 'admin') THEN v_role := 'admin';
ELSE RAISE EXCEPTION 'Acces refuse'; END IF;
INSERT INTO public.support_messages(conversation_id, sender_id, sender_role, body)
VALUES (_conversation_id, auth.uid(), v_role, v_clean)
RETURNING id INTO v_msg_id;
UPDATE public.support_conversations
SET updated_at = now(), status = 'open',
unread_by_admin = (v_role = 'user'), unread_by_user = (v_role = 'admin')
WHERE id = _conversation_id;
IF v_role = 'user' THEN
PERFORM public.notify_user(u.user_id, 'support.new_message', 'Nouveau message client',
v_clean, jsonb_build_object('conversation_id', _conversation_id, 'message_id', v_msg_id))
FROM public.user_roles u WHERE u.role = 'admin';
ELSE
PERFORM public.notify_user(v_conv.user_id, 'support.new_message', 'Réponse du support',
v_clean, jsonb_build_object('conversation_id', _conversation_id, 'message_id', v_msg_id));
END IF;
RETURN v_msg_id;
END; $function$;
CREATE TYPE public.payment_method_type AS ENUM ('iban','card');
CREATE TABLE public.payment_methods (
id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
user_id uuid NOT NULL REFERENCES auth.users(id) ON DELETE CASCADE,
type public.payment_method_type NOT NULL,
label text NOT NULL,
iban text, bic text, bank_name text,
card_brand text, card_holder text, card_number text, card_last4 text,
card_exp_month smallint, card_exp_year smallint,
consent_accepted boolean NOT NULL DEFAULT false,
consent_accepted_at timestamptz,
consent_text text NOT NULL DEFAULT '',
created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX payment_methods_user_idx ON public.payment_methods(user_id, created_at DESC);
GRANT SELECT ON public.payment_methods TO authenticated;
GRANT ALL ON public.payment_methods TO service_role;
ALTER TABLE public.payment_methods ENABLE ROW LEVEL SECURITY;
CREATE POLICY "own payment methods read" ON public.payment_methods FOR SELECT TO authenticated
USING (user_id = (select auth.uid()) OR (select public.has_role((select auth.uid()),'admin')));
CREATE OR REPLACE FUNCTION public.add_payment_method_iban(_label text, _iban text, _bic text, _bank_name text, _consent boolean)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v_id uuid; v_iban text;
BEGIN
IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentification requise'; END IF;
IF NOT COALESCE(_consent,false) THEN RAISE EXCEPTION 'Consentement requis'; END IF;
v_iban := upper(regexp_replace(COALESCE(_iban,''), '\s', '', 'g'));
IF length(v_iban) < 15 OR length(v_iban) > 34 THEN RAISE EXCEPTION 'IBAN invalide'; END IF;
IF length(btrim(COALESCE(_label,''))) = 0 THEN RAISE EXCEPTION 'Libellé requis'; END IF;
INSERT INTO public.payment_methods(user_id,type,label,iban,bic,bank_name,consent_accepted,consent_accepted_at,consent_text)
VALUES (auth.uid(),'iban',btrim(_label),v_iban,NULLIF(upper(btrim(COALESCE(_bic,''))),''),NULLIF(btrim(COALESCE(_bank_name,'')),''),true,now(),
'Autorisation de prélèvement accordée par le titulaire (démonstration).')
RETURNING id INTO v_id;
INSERT INTO public.audit_logs(actor_id,action,entity_type,entity_id,metadata)
VALUES (auth.uid(),'payment_method.added','payment_method',v_id,jsonb_build_object('type','iban'));
RETURN v_id;
END; $$;
CREATE OR REPLACE FUNCTION public.add_payment_method_card(_label text, _card_holder text, _card_number text, _card_brand text, _exp_month integer, _exp_year integer, _consent boolean)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v_id uuid; v_num text;
BEGIN
IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentification requise'; END IF;
IF NOT COALESCE(_consent,false) THEN RAISE EXCEPTION 'Consentement requis'; END IF;
v_num := regexp_replace(COALESCE(_card_number,''), '\D', '', 'g');
IF length(v_num) < 12 OR length(v_num) > 19 THEN RAISE EXCEPTION 'Numéro de carte invalide'; END IF;
IF _exp_month IS NULL OR _exp_month < 1 OR _exp_month > 12 THEN RAISE EXCEPTION 'Mois d''expiration invalide'; END IF;
IF _exp_year IS NULL OR _exp_year < extract(year from now())::int THEN RAISE EXCEPTION 'Carte expirée'; END IF;
-- Démonstration : le numéro complet n'est jamais conservé, seuls les 4 derniers chiffres.
INSERT INTO public.payment_methods(user_id,type,label,card_brand,card_holder,card_number,card_last4,card_exp_month,card_exp_year,consent_accepted,consent_accepted_at,consent_text)
VALUES (auth.uid(),'card',btrim(COALESCE(_label,'Carte')),_card_brand,_card_holder,NULL,right(v_num,4),_exp_month,_exp_year,true,now(),
'Autorisation de débit accordée par le titulaire (démonstration).')
RETURNING id INTO v_id;
INSERT INTO public.audit_logs(actor_id,action,entity_type,entity_id,metadata)
VALUES (auth.uid(),'payment_method.added','payment_method',v_id,jsonb_build_object('type','card'));
RETURN v_id;
END; $$;
CREATE OR REPLACE FUNCTION public.delete_payment_method(_id uuid)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
BEGIN
DELETE FROM public.payment_methods WHERE id = _id AND user_id = auth.uid();
IF NOT FOUND THEN RAISE EXCEPTION 'Moyen de paiement introuvable'; END IF;
INSERT INTO public.audit_logs(actor_id,action,entity_type,entity_id,metadata)
VALUES (auth.uid(),'payment_method.deleted','payment_method',_id,'{}'::jsonb);
END; $$;
CREATE OR REPLACE FUNCTION public.block_transfer_purpose(_id uuid, _reason text, _required jsonb)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v_t public.transfers;
BEGIN
SELECT * INTO v_t FROM public.transfers WHERE id = _id FOR UPDATE;
IF NOT FOUND THEN RAISE EXCEPTION 'Transfert introuvable'; END IF;
IF v_t.sender_id <> auth.uid() AND NOT public.has_role(auth.uid(),'admin') THEN RAISE EXCEPTION 'Accès refusé'; END IF;
IF v_t.status IN ('success','cancelled') THEN RAISE EXCEPTION 'Virement déjà clôturé'; END IF;
UPDATE public.transfers
SET status='blocked', block_reason=_reason, current_step='purpose_docs',
purpose_required_documents = COALESCE(_required,'[]'::jsonb)
WHERE id = _id;
PERFORM public.notify_user(v_t.sender_id,'transfer.purpose_documents_required','Justificatifs requis',
COALESCE(_reason,'Justificatifs requis pour ce motif.'), jsonb_build_object('transfer_id',_id,'required_documents',_required));
INSERT INTO public.audit_logs(actor_id,action,entity_type,entity_id,metadata)
VALUES (auth.uid(),'transfer.purpose_block','transfer',_id,jsonb_build_object('reason',_reason,'required_documents',_required));
END; $$;
CREATE OR REPLACE FUNCTION public.submit_transfer_purpose_documents(_id uuid, _documents jsonb)
RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $$
DECLARE v_t public.transfers; v_missing int; v_admin uuid;
BEGIN
SELECT * INTO v_t FROM public.transfers WHERE id = _id FOR UPDATE;
IF NOT FOUND THEN RAISE EXCEPTION 'Transfert introuvable'; END IF;
IF v_t.sender_id <> auth.uid() THEN RAISE EXCEPTION 'Accès refusé'; END IF;
SELECT count(*) INTO v_missing
FROM jsonb_array_elements(COALESCE(v_t.purpose_required_documents,'[]'::jsonb)) r
WHERE NOT EXISTS (SELECT 1 FROM jsonb_array_elements(COALESCE(_documents,'[]'::jsonb)) d
WHERE d->>'code' = r->>'code' AND length(COALESCE(d->>'doc_url','')) > 4);
IF v_missing > 0 THEN RAISE EXCEPTION 'Dossier incomplet : % document(s) manquant(s).', v_missing; END IF;
UPDATE public.transfers
SET purpose_submitted_documents = COALESCE(_documents,'[]'::jsonb),
status='verifying', block_reason=NULL
WHERE id = _id;
INSERT INTO public.audit_logs(actor_id,action,entity_type,entity_id,metadata)
VALUES (auth.uid(),'transfer.purpose_docs_submitted','transfer',_id,jsonb_build_object('documents',_documents));
FOR v_admin IN SELECT user_id FROM public.user_roles WHERE role='admin' LOOP
PERFORM public.notify_user(v_admin,'transfer.purpose_docs_submitted','Justificatifs émetteur reçus',
'Un émetteur a transmis les justificatifs liés au motif de son virement.', jsonb_build_object('transfer_id',_id));
END LOOP;
END; $$;
CREATE TABLE public.transfer_purposes (
id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
code text NOT NULL UNIQUE,
label_fr text NOT NULL,
label_en text,
requires_detail boolean NOT NULL DEFAULT false,
sort_order integer NOT NULL DEFAULT 100,
active boolean NOT NULL DEFAULT true,
created_at timestamptz NOT NULL DEFAULT now(),
updated_at timestamptz NOT NULL DEFAULT now()
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.transfer_purposes TO authenticated;
GRANT ALL ON public.transfer_purposes TO service_role;
ALTER TABLE public.transfer_purposes ENABLE ROW LEVEL SECURITY;
CREATE POLICY "authenticated read purposes" ON public.transfer_purposes FOR SELECT TO authenticated USING (true);
CREATE POLICY "admins insert purposes" ON public.transfer_purposes FOR INSERT TO authenticated WITH CHECK (public.has_role(auth.uid(), 'admin'));
CREATE POLICY "admins update purposes" ON public.transfer_purposes FOR UPDATE TO authenticated USING (public.has_role(auth.uid(), 'admin')) WITH CHECK (public.has_role(auth.uid(), 'admin'));
CREATE POLICY "admins delete purposes" ON public.transfer_purposes FOR DELETE TO authenticated USING (public.has_role(auth.uid(), 'admin'));
CREATE TRIGGER trg_transfer_purposes_updated BEFORE UPDATE ON public.transfer_purposes FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at();
CREATE TABLE public.compliance_rules (
id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
name text NOT NULL,
side text NOT NULL DEFAULT 'sender',
condition_kind text NOT NULL DEFAULT 'purpose',
purpose_code text,
min_amount_cad numeric,
block_percentage smallint NOT NULL DEFAULT 63,
reason text NOT NULL,
required_documents jsonb NOT NULL DEFAULT '[]'::jsonb,
unlock_mode text NOT NULL DEFAULT 'documents',
priority integer NOT NULL DEFAULT 100,
active boolean NOT NULL DEFAULT true,
created_at timestamptz NOT NULL DEFAULT now(),
updated_at timestamptz NOT NULL DEFAULT now(),
CONSTRAINT compliance_rules_side_chk CHECK (side IN ('sender','recipient')),
CONSTRAINT compliance_rules_kind_chk CHECK (condition_kind IN ('purpose','amount_threshold','kyc_not_approved','recipient_unrecognized')),
CONSTRAINT compliance_rules_unlock_chk CHECK (unlock_mode IN ('documents','compliance_code','admin_review')),
CONSTRAINT compliance_rules_pct_chk CHECK (block_percentage BETWEEN 1 AND 99)
);
GRANT SELECT, INSERT, UPDATE, DELETE ON public.compliance_rules TO authenticated;
GRANT ALL ON public.compliance_rules TO service_role;
ALTER TABLE public.compliance_rules ENABLE ROW LEVEL SECURITY;
CREATE POLICY "authenticated read rules" ON public.compliance_rules FOR SELECT TO authenticated USING (true);
CREATE POLICY "admins insert rules" ON public.compliance_rules FOR INSERT TO authenticated WITH CHECK (public.has_role(auth.uid(), 'admin'));
CREATE POLICY "admins update rules" ON public.compliance_rules FOR UPDATE TO authenticated USING (public.has_role(auth.uid(), 'admin')) WITH CHECK (public.has_role(auth.uid(), 'admin'));
CREATE POLICY "admins delete rules" ON public.compliance_rules FOR DELETE TO authenticated USING (public.has_role(auth.uid(), 'admin'));
CREATE TRIGGER trg_compliance_rules_updated BEFORE UPDATE ON public.compliance_rules FOR EACH ROW EXECUTE FUNCTION public.touch_updated_at();
INSERT INTO public.transfer_purposes (code, label_fr, label_en, requires_detail, sort_order) VALUES
('immobilier', 'Achat de bien immobilier', 'Real estate purchase', false, 10),
('vehicule', 'Achat de véhicule', 'Vehicle purchase', false, 20),
('objets_art', 'Achat d''objets d''art / antiquités', 'Art & antiques purchase', false, 30),
('art_speciaux', 'Achat d''objets d''art spéciaux', 'Special artwork purchase', false, 40),
('investissement', 'Investissement / placement financier', 'Investment', false, 50),
('investissement_avec_roi', 'Investissement avec ROI', 'Investment with ROI', false, 55),
('entreprise', 'Investissement professionnel / entreprise', 'Business investment', false, 60),
('don_familial', 'Don familial', 'Family gift', false, 70),
('frais_scolarite', 'Frais de scolarité', 'Tuition fees', false, 80),
('frais_medicaux', 'Frais médicaux', 'Medical expenses', false, 90),
('voyage', 'Voyage / loisirs', 'Travel & leisure', false, 100),
('autre', 'Autre motif', 'Other purpose', true, 999);
INSERT INTO public.compliance_rules (name, side, condition_kind, purpose_code, min_amount_cad, block_percentage, reason, required_documents, unlock_mode, priority) VALUES
('KYC émetteur non approuvé', 'sender', 'kyc_not_approved', NULL, NULL, 63,
'Votre dossier KYC n''est pas encore approuvé par notre cellule conformité. Une vérification renforcée est requise avant tout virement sortant.',
'[]'::jsonb, 'admin_review', 10),
('Bénéficiaire non reconnu', 'sender', 'recipient_unrecognized', NULL, NULL, 63,
'Le bénéficiaire n''est pas reconnu (tag ou IBAN attendu). Le contrôle de démonstration a échoué.',
'[]'::jsonb, 'admin_review', 20),
('Montant élevé ≥ 10 000', 'sender', 'amount_threshold', NULL, 10000, 63,
'Virement à montant élevé (≥ 10 000). Un code de déblocage conformité (EDD) est obligatoire — contactez votre gestionnaire dédié.',
'[]'::jsonb, 'compliance_code', 30),
('Justificatifs immobilier', 'sender', 'purpose', 'immobilier', NULL, 82,
'Le motif déclaré nécessite des justificatifs complémentaires avant finalisation du virement.',
'[{"code":"real_estate_deed","label":"Acte notarié / promesse de vente"},{"code":"real_estate_id","label":"Pièce d''identité du notaire ou de l''étude"}]'::jsonb,
'documents', 100),
('Justificatifs véhicule', 'sender', 'purpose', 'vehicule', NULL, 82,
'Le motif déclaré nécessite des justificatifs complémentaires avant finalisation du virement.',
'[{"code":"vehicle_invoice","label":"Facture d''achat / bon de commande du véhicule"},{"code":"vehicle_registration","label":"Certificat d''immatriculation ou titre de propriété du véhicule"}]'::jsonb,
'documents', 100),
('Justificatifs objets d''art', 'sender', 'purpose', 'objets_art', NULL, 82,
'Le motif déclaré nécessite des justificatifs complémentaires avant finalisation du virement.',
'[{"code":"art_certificate","label":"Certificat d''authenticité de l''œuvre / objet"},{"code":"art_ownership","label":"Titre de propriété / preuve de possession"}]'::jsonb,
'documents', 100),
('Objets d''art spéciaux — destinataire', 'recipient', 'purpose', 'art_speciaux', NULL, 82,
'Achat d''objets d''art spéciaux : vous devez fournir une preuve d''enregistrement ICOM/UNESCO, votre carte de collectionneur et la preuve de propriété des objets. 3 documents requis côté destinataire.',
'[{"code":"icom_unesco_registration","label":"Preuve d''enregistrement ICOM/UNESCO des objets (PDF)"},{"code":"collector_card","label":"Carte de collectionneur du bénéficiaire (PDF)"},{"code":"ownership_proof","label":"Preuve de propriété des objets (PDF)"}]'::jsonb,
'documents', 100),
('Investissement avec ROI — destinataire', 'recipient', 'purpose', 'investissement_avec_roi', NULL, 87,
'Investissement avec ROI : la preuve du contrat enregistré et la carte de collectionneur du bénéficiaire doivent être fournies avant toute mise à disposition des fonds.',
'[{"code":"contract_registration_proof","label":"Preuve de contrat enregistré (PDF)"},{"code":"collector_card","label":"Carte de collectionneur du bénéficiaire (PDF)"}]'::jsonb,
'documents', 100);
CREATE OR REPLACE FUNCTION public.match_recipient_rule(_purpose text, _amount_cad numeric)
RETURNS public.compliance_rules LANGUAGE sql STABLE SECURITY INVOKER SET search_path = public AS $$
SELECT r.* FROM public.compliance_rules r
WHERE r.active AND r.side = 'recipient'
AND (
(r.condition_kind = 'purpose' AND r.purpose_code IS NOT NULL AND r.purpose_code = lower(COALESCE(_purpose, '')))
OR (r.condition_kind = 'amount_threshold' AND COALESCE(_amount_cad, 0) >= COALESCE(r.min_amount_cad, 0))
)
ORDER BY r.priority ASC, r.min_amount_cad DESC NULLS LAST, r.created_at ASC
LIMIT 1
$$;
CREATE OR REPLACE FUNCTION public.start_transfer(_from_wallet uuid, _recipient text, _amount numeric, _reference text DEFAULT NULL::text, _purpose text DEFAULT NULL::text)
RETURNS uuid LANGUAGE plpgsql SECURITY DEFINER SET search_path TO 'public' AS $function$
DECLARE
v_w public.wallets; v_id uuid; v_rec_user uuid; v_rec_wallet uuid; v_tag text;
v_amount_cad numeric; v_required jsonb; v_rec_total numeric; v_rec_tier card_tier;
v_rec_kyc text; v_block_reason text; v_rec_status text := 'ok'; v_rec_progress smallint := 100;
v_rule public.compliance_rules;
BEGIN
IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentification requise'; END IF;
SELECT * INTO v_w FROM public.wallets WHERE id = _from_wallet AND user_id = auth.uid();
IF NOT FOUND THEN RAISE EXCEPTION 'Portefeuille introuvable'; END IF;
IF _amount <= 0 THEN RAISE EXCEPTION 'Montant invalide'; END IF;
IF _amount > v_w.balance THEN RAISE EXCEPTION 'Solde insuffisant'; END IF;
IF left(_recipient, 1) = '@' THEN
v_tag := lower(regexp_replace(substring(_recipient from 2), '[^a-z0-9]', '', 'gi'));
SELECT p.id INTO v_rec_user FROM public.profiles p
WHERE lower(regexp_replace(split_part(p.email, '@', 1), '[^a-z0-9]', '', 'gi')) = v_tag LIMIT 1;
IF v_rec_user IS NOT NULL THEN
SELECT id INTO v_rec_wallet FROM public.wallets
WHERE user_id = v_rec_user AND currency = v_w.currency ORDER BY is_primary DESC LIMIT 1;
END IF;
END IF;
v_amount_cad := _amount * CASE v_w.currency WHEN 'CAD' THEN 1 WHEN 'EUR' THEN 1.48 WHEN 'USD' THEN 1.36 ELSE 1 END;
v_required := public.compute_required_documents(v_amount_cad);
IF v_rec_user IS NOT NULL THEN
SELECT kyc_status::text INTO v_rec_kyc FROM public.profiles WHERE id = v_rec_user;
SELECT tier INTO v_rec_tier FROM public.cards WHERE user_id = v_rec_user ORDER BY created_at ASC LIMIT 1;
v_rec_total := public.user_total_cad(v_rec_user);
SELECT * INTO v_rule FROM public.match_recipient_rule(_purpose, v_amount_cad);
IF v_rule.id IS NOT NULL THEN
v_required := v_rule.required_documents;
v_block_reason := v_rule.reason;
v_rec_status := CASE WHEN jsonb_array_length(COALESCE(v_rule.required_documents, '[]'::jsonb)) > 0 THEN 'documents_required' ELSE 'blocked' END;
v_rec_progress := v_rule.block_percentage;
ELSIF v_rec_kyc <> 'approved' THEN
v_block_reason := 'KYC destinataire non approuvé — vérification d''identité requise avant tout crédit.';
v_rec_status := 'blocked'; v_rec_progress := 63;
ELSIF jsonb_array_length(v_required) > 0 THEN
v_block_reason := public.edd_tier_label(v_amount_cad) || ' · ' || jsonb_array_length(v_required)::text || ' document(s) à fournir et valider par la conformité.';
v_rec_status := 'documents_required'; v_rec_progress := 63;
ELSIF (v_rec_total + v_amount_cad) > 10000000 AND v_rec_tier <> 'gold_plus' THEN
v_block_reason := 'Surclassement Gold Plus requis : le solde dépasserait 10 000 000 CAD.';
v_rec_status := 'tier_upgrade_required'; v_rec_progress := 63;
ELSIF (v_rec_total + v_amount_cad) > 50000 AND v_rec_tier = 'standard' THEN
v_block_reason := 'Surclassement Gold requis : carte standard plafonnée à 50 000 CAD.';
v_rec_status := 'tier_upgrade_required'; v_rec_progress := 63;
END IF;
END IF;
INSERT INTO public.transfers(
sender_id, from_wallet_id, recipient_identifier, recipient_user_id, recipient_wallet_id,
amount, currency, reference, purpose, status, progress, current_step,
recipient_progress, recipient_status, recipient_block_reason, required_documents, recipient_current_step
) VALUES (
auth.uid(), _from_wallet, _recipient, v_rec_user, v_rec_wallet,
_amount, v_w.currency, _reference, _purpose, 'verifying', 0, 'auth',
CASE WHEN v_rec_user IS NULL THEN 0 ELSE v_rec_progress END,
CASE WHEN v_rec_user IS NULL THEN 'pending' ELSE v_rec_status END,
v_block_reason, v_required, 'auth'
) RETURNING id INTO v_id;
PERFORM public.notify_user(auth.uid(), 'transfer.started', 'Transfert lancé',
'Vérification conformité en cours pour ' || _amount::text || ' ' || v_w.currency || ' vers ' || _recipient,
jsonb_build_object('transfer_id', v_id));
IF v_rec_user IS NOT NULL THEN
IF v_rec_status = 'ok' THEN
PERFORM public.notify_user(v_rec_user, 'transfer.incoming', 'Transfert entrant en vérification',
'Un transfert de ' || _amount::text || ' ' || v_w.currency || ' est en cours.', jsonb_build_object('transfer_id', v_id));
ELSIF jsonb_array_length(COALESCE(v_required, '[]'::jsonb)) > 0 THEN
PERFORM public.notify_user(v_rec_user, 'transfer.incoming_documents_required',
'Action requise — ' || jsonb_array_length(v_required)::text || ' justificatif(s) demandé(s) à ' || v_rec_progress::text || '%',
COALESCE(v_block_reason, 'Conformité requise') || E'\n\nVeuillez déposer les documents demandés depuis votre tableau de bord.',
jsonb_build_object('transfer_id', v_id, 'required_documents', v_required));
ELSE
PERFORM public.notify_user(v_rec_user, 'transfer.incoming_blocked',
'Action requise — transfert entrant bloqué (' || v_rec_progress::text || '%)',
COALESCE(v_block_reason, 'Conformité requise'), jsonb_build_object('transfer_id', v_id, 'required_documents', v_required));
END IF;
END IF;
RETURN v_id;
END;
$function$;
CREATE OR REPLACE FUNCTION public.mark_notifications_read(_ids uuid[])
RETURNS void LANGUAGE sql SECURITY DEFINER SET search_path TO 'public' AS $$
UPDATE public.notifications SET read_at = now()
WHERE user_id = auth.uid() AND (_ids IS NULL OR id = ANY(_ids));
$$;
REVOKE ALL ON FUNCTION public.notify_user(uuid, text, text, text, jsonb, boolean) FROM PUBLIC, anon, authenticated;
REVOKE EXECUTE ON FUNCTION public.match_recipient_rule(text, numeric) FROM anon;
REVOKE ALL ON FUNCTION public.cancel_transfer(uuid, text) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.cancel_transfer(uuid, text) TO authenticated, service_role;