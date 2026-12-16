CREATE OR REPLACE FUNCTION public.complete_transfer_documented(_id uuid) RETURNS jsonb LANGUAGE plpgsql SECURITY DEFINER SET search_path=public AS $$
DECLARE v_t public.transfers; v_reason text;
BEGIN
 IF auth.uid() IS NULL THEN RAISE EXCEPTION 'Authentification requise'; END IF;
 SELECT * INTO v_t FROM public.transfers WHERE id=_id FOR UPDATE;
 IF NOT FOUND OR (v_t.sender_id <> auth.uid() AND NOT public.has_role(auth.uid(),'admin')) THEN RAISE EXCEPTION 'Transfert introuvable'; END IF;
 BEGIN
  PERFORM public.complete_transfer(_id);
  RETURN jsonb_build_object('status','success');
 EXCEPTION WHEN OTHERS THEN
  v_reason := CASE WHEN SQLERRM ILIKE '%solde insuffisant%' OR SQLERRM ILIKE '%KYC%' OR SQLERRM ILIKE '%destinataire%' OR SQLERRM ILIKE '%annul%' OR SQLERRM ILIKE '%justificatif%' OR SQLERRM ILIKE '%devise%' OR SQLERRM ILIKE '%montant invalide%' OR SQLERRM ILIKE '%compte%' OR SQLERRM ILIKE '%portefeuille%' THEN SQLERRM ELSE 'La finalisation a été refusée. Aucun fonds n''a été débité par cette demande.' END;
 END;
 UPDATE public.transfers SET status='blocked',block_reason=v_reason,updated_at=now() WHERE id=_id AND status='verifying';
 RETURN jsonb_build_object('status','failed','reason',v_reason);
END; $$;
REVOKE ALL ON FUNCTION public.complete_transfer_documented(uuid) FROM PUBLIC,anon;
GRANT EXECUTE ON FUNCTION public.complete_transfer_documented(uuid) TO authenticated;