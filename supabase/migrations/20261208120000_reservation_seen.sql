-- Aba "Últimos agendamentos" do painel: a atendente marca que viu cada
-- reserva nova (substitui o aviso por WhatsApp enquanto ele está parado).
-- Mesmo padrão do set_attendance: só uma RPC restrita escreve esses campos.

ALTER TABLE public.reservations
  ADD COLUMN seen_at timestamptz,
  ADD COLUMN seen_by uuid REFERENCES auth.users(id);

COMMENT ON COLUMN public.reservations.seen_at IS 'Quando a atendente marcou a reserva como vista na aba "Últimos agendamentos" (null = ainda não vista).';

-- Reservas pagas que já existiam quando a aba foi criada contam como vistas
-- (senão a aba abriria com todas como "novas"). seen_by fica null = marcação
-- automática. Desliga só o trigger de updated_at pra não mexer na data de
-- atualização dessas reservas; o de ocupação não reage a essas colunas.
ALTER TABLE public.reservations DISABLE TRIGGER update_reservations_updated_at;
UPDATE public.reservations
SET seen_at = COALESCE(paid_at, created_at, now())
WHERE status = 'paid' AND seen_at IS NULL;
ALTER TABLE public.reservations ENABLE TRIGGER update_reservations_updated_at;

-- p_seen = true marca como vista; false desfaz (volta pra "nova").
CREATE OR REPLACE FUNCTION public.set_reservations_seen(p_ids uuid[], p_seen boolean)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $$
BEGIN
  IF NOT (has_role(auth.uid(), 'atendente'::app_role) OR has_role(auth.uid(), 'admin'::app_role)) THEN
    RAISE EXCEPTION 'not authorized';
  END IF;

  UPDATE public.reservations
  SET seen_at = CASE WHEN p_seen THEN now() ELSE NULL END,
      seen_by = CASE WHEN p_seen THEN auth.uid() ELSE NULL END
  WHERE id = ANY(p_ids)
    AND (p_seen IS FALSE OR seen_at IS NULL);
END;
$$;

REVOKE EXECUTE ON FUNCTION public.set_reservations_seen(uuid[], boolean) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.set_reservations_seen(uuid[], boolean) TO authenticated;
