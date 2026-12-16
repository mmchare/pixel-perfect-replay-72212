CREATE TABLE public.transfer_refusals (
 id uuid PRIMARY KEY DEFAULT gen_random_uuid(),
 sender_id uuid NOT NULL REFERENCES public.profiles(id) ON DELETE CASCADE,
 recipient_user_id uuid REFERENCES public.profiles(id) ON DELETE SET NULL,
 recipient_identifier text NOT NULL,
 amount numeric, currency text,
 reference text, purpose text, block_reason text NOT NULL,
 created_at timestamptz NOT NULL DEFAULT now()
);
CREATE INDEX transfer_refusals_sender_idx ON public.transfer_refusals(sender_id);
CREATE INDEX transfer_refusals_recipient_created_idx ON public.transfer_refusals(recipient_user_id,created_at DESC,id DESC);
GRANT SELECT ON public.transfer_refusals TO authenticated;
GRANT ALL ON public.transfer_refusals TO service_role;
ALTER TABLE public.transfer_refusals ENABLE ROW LEVEL SECURITY;
CREATE POLICY "Transfer parties read refusal receipts" ON public.transfer_refusals FOR SELECT TO authenticated USING (auth.uid() = sender_id OR auth.uid() = recipient_user_id);
CREATE VIEW public.transfer_receipt_records WITH (security_invoker = true) AS
 SELECT id,sender_id,recipient_user_id,recipient_identifier,amount,currency,reference,purpose,status::text AS status,progress,recipient_status,recipient_progress,block_reason,recipient_block_reason,current_step,created_at,updated_at FROM public.transfers
 UNION ALL
 SELECT id,sender_id,recipient_user_id,recipient_identifier,amount,COALESCE(currency,'—'),reference,purpose,'failed'::text,0::smallint,'not_credited'::text,0::smallint,block_reason,NULL::text,NULL::text,created_at,created_at FROM public.transfer_refusals;
GRANT SELECT ON public.transfer_receipt_records TO authenticated,service_role;
CREATE OR REPLACE FUNCTION public.start_transfer_documented(_from_wallet uuid, _recipient text, _amount numeric, _reference text DEFAULT NULL, _purpose text DEFAULT NULL)
RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path = public AS $$
DECLARE v_id uuid; v_recipient uuid; v_matches bigint; v_currency text; v_reason text; v_tag text;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentification requise'; END IF;
 IF length(COALESCE(_recipient,'')) > 200 OR length(COALESCE(_reference,'')) > 2000 OR length(COALESCE(_purpose,'')) > 200 THEN RAISE EXCEPTION 'Informations trop longues'; END IF;
 SELECT currency::text INTO v_currency FROM public.wallets WHERE id = _from_wallet AND user_id = auth.uid();
 IF left(trim(COALESCE(_recipient,'')),1) = '@' THEN
  v_tag := lower(regexp_replace(substring(trim(_recipient) from 2),'[^a-z0-9]','','gi'));
  SELECT count(*), (array_agg(p.id))[1] INTO v_matches,v_recipient FROM public.profiles p WHERE lower(regexp_replace(split_part(p.email,'@',1),'[^a-z0-9]','','gi')) = v_tag;
  IF v_matches <> 1 THEN v_recipient := NULL; END IF;
 END IF;
 BEGIN
  IF v_currency IS NULL THEN RAISE EXCEPTION 'Portefeuille introuvable'; END IF;
  IF trim(COALESCE(_recipient,'')) = '' THEN RAISE EXCEPTION 'Destinataire requis'; END IF;
  IF _amount IS NULL OR _amount::text IN ('NaN','Infinity','-Infinity') OR _amount <= 0 THEN RAISE EXCEPTION 'Montant invalide'; END IF;
  IF trim(COALESCE(_purpose,'')) = '' THEN RAISE EXCEPTION 'Le motif du virement est obligatoire'; END IF;
  IF v_matches > 1 THEN RAISE EXCEPTION 'Destinataire ambigu'; END IF;
  v_id := public.start_transfer(_from_wallet,trim(_recipient),_amount,_reference,_purpose);
  RETURN jsonb_build_object('id',v_id,'status','verifying');
 EXCEPTION WHEN OTHERS THEN
  v_reason := CASE WHEN SQLERRM IN ('Solde insuffisant','Montant invalide','Portefeuille introuvable','Destinataire requis','Destinataire ambigu','Le motif du virement est obligatoire') THEN SQLERRM ELSE 'La demande de virement a été refusée. Aucun virement n''a été créé et aucun fonds n''a été débité.' END;
 END;
 INSERT INTO public.transfer_refusals(sender_id,recipient_user_id,recipient_identifier,amount,currency,reference,purpose,block_reason)
 VALUES(auth.uid(),v_recipient,COALESCE(trim(_recipient),''),CASE WHEN _amount::text IN ('NaN','Infinity','-Infinity') THEN NULL ELSE _amount END,v_currency,_reference,_purpose,v_reason) RETURNING id INTO v_id;
 IF v_recipient IS NOT NULL THEN
  PERFORM public.notify_user(v_recipient,'transfer.refused','Virement refusé — justificatif disponible','Une tentative de virement a été refusée. Consultez votre justificatif privé.',jsonb_build_object('transfer_id',v_id,'receipt_available',true));
 END IF;
 RETURN jsonb_build_object('id',v_id,'status','failed','reason',v_reason);
END; $$;
REVOKE ALL ON FUNCTION public.start_transfer_documented(uuid,text,numeric,text,text) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.start_transfer_documented(uuid,text,numeric,text,text) TO authenticated;