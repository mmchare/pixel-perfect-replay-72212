CREATE OR REPLACE FUNCTION public.complete_transfer(_id uuid) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE v_t public.transfers; v_source public.wallets; v_target public.wallets; v_sender_kyc text; v_target_kyc text;
BEGIN
IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentification requise'; END IF;
SELECT * INTO v_t FROM public.transfers WHERE id=_id FOR UPDATE;
IF NOT FOUND THEN RAISE EXCEPTION 'Transfert introuvable'; END IF;
IF v_t.sender_id <> auth.uid() AND NOT public.has_role(auth.uid(),'admin') THEN RAISE EXCEPTION 'Accès refusé'; END IF;
IF v_t.status='success' THEN RETURN; END IF;
IF v_t.status='cancelled' THEN RAISE EXCEPTION 'Virement annulé : débit interdit'; END IF;
IF v_t.status <> 'verifying' THEN RAISE EXCEPTION 'Virement bloqué : validation requise'; END IF;
IF v_t.recipient_user_id IS NULL OR v_t.recipient_wallet_id IS NULL THEN RAISE EXCEPTION 'Destinataire non identifié : débit interdit'; END IF;
IF v_t.recipient_status IS DISTINCT FROM 'ok' THEN RAISE EXCEPTION 'Conformité destinataire non validée'; END IF;
IF v_t.amount IS NULL OR v_t.amount <= 0 OR v_t.amount::text IN ('NaN','Infinity','-Infinity') THEN RAISE EXCEPTION 'Montant invalide'; END IF;
IF jsonb_array_length(COALESCE(v_t.required_documents,'[]')) > jsonb_array_length(COALESCE(v_t.submitted_documents,'[]')) OR jsonb_array_length(COALESCE(v_t.purpose_required_documents,'[]')) > jsonb_array_length(COALESCE(v_t.purpose_submitted_documents,'[]')) THEN RAISE EXCEPTION 'Justificatifs non validés'; END IF;
SELECT kyc_status::text INTO v_sender_kyc FROM public.profiles WHERE id=v_t.sender_id;
SELECT kyc_status::text INTO v_target_kyc FROM public.profiles WHERE id=v_t.recipient_user_id;
IF COALESCE(v_sender_kyc,'') NOT IN ('approved','verified') OR COALESCE(v_target_kyc,'') NOT IN ('approved','verified') THEN RAISE EXCEPTION 'Identité non validée'; END IF;
PERFORM id FROM public.wallets WHERE id IN (v_t.from_wallet_id,v_t.recipient_wallet_id) ORDER BY id FOR UPDATE;
SELECT * INTO v_source FROM public.wallets WHERE id=v_t.from_wallet_id;
SELECT * INTO v_target FROM public.wallets WHERE id=v_t.recipient_wallet_id;
IF v_source.id IS NULL OR v_target.id IS NULL OR v_source.user_id <> v_t.sender_id OR v_target.user_id <> v_t.recipient_user_id OR v_source.currency <> v_t.currency OR v_target.currency <> v_t.currency THEN RAISE EXCEPTION 'Comptes de virement invalides'; END IF;
IF v_source.balance < v_t.amount THEN RAISE EXCEPTION 'Solde insuffisant : débit interdit'; END IF;
UPDATE public.wallets SET balance=balance-v_t.amount WHERE id=v_t.from_wallet_id;
UPDATE public.wallets SET balance=balance+v_t.amount WHERE id=v_t.recipient_wallet_id;
UPDATE public.transfers SET status='success',progress=100,current_step='confirm',block_reason=NULL WHERE id=_id;
PERFORM public.notify_user(v_t.sender_id,'transfer.success','Transfert confirmé','Virement de démonstration confirmé.',jsonb_build_object('transfer_id',_id));
PERFORM public.notify_user(v_t.recipient_user_id,'transfer.received','Fonds reçus','Virement de démonstration reçu.',jsonb_build_object('transfer_id',_id));
END; $$;
CREATE OR REPLACE FUNCTION public.update_transfer_progress(_id uuid,_progress smallint,_step text) RETURNS void LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
BEGIN
UPDATE public.transfers SET progress=LEAST(100,GREATEST(0,_progress)),current_step=_step WHERE id=_id AND status='verifying' AND (sender_id=auth.uid() OR public.has_role(auth.uid(),'admin'));
END; $$;