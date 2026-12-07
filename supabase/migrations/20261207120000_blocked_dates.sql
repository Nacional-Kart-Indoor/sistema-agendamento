-- Bloqueio de datas pela atendente (aba "Bloqueios" do painel): no dia
-- bloqueado o site não deixa agendar — o calendário desabilita o dia, a
-- disponibilidade volta sem vagas e o create-reservation recusa a reserva.
-- Não mexe em reservas já pagas desse dia (a atendente resolve com o cliente).

CREATE TABLE public.datas_bloqueadas (
  data date PRIMARY KEY,
  motivo text,
  created_by uuid REFERENCES auth.users(id),
  created_at timestamptz NOT NULL DEFAULT now()
);

ALTER TABLE public.datas_bloqueadas ENABLE ROW LEVEL SECURITY;

-- Staff lê tudo (inclusive o motivo, que é interno).
CREATE POLICY datas_bloqueadas_select_staff ON public.datas_bloqueadas
  FOR SELECT
  USING (has_role(auth.uid(), 'atendente'::app_role) OR has_role(auth.uid(), 'admin'::app_role));

COMMENT ON TABLE public.datas_bloqueadas IS 'Dias em que o agendamento online fica fechado. Escrita só via block_date()/unblock_date(); o site público só vê as datas via get_blocked_dates() (sem o motivo).';

-- ─── Público: só as datas, sem motivo (usado no calendário do site) ─────────
CREATE OR REPLACE FUNCTION public.get_blocked_dates(p_from date, p_to date)
RETURNS SETOF date
LANGUAGE sql
STABLE
SECURITY DEFINER
SET search_path TO 'public'
AS $$
  SELECT data FROM public.datas_bloqueadas
  WHERE data BETWEEN p_from AND p_to
  ORDER BY data;
$$;

GRANT EXECUTE ON FUNCTION public.get_blocked_dates(date, date) TO anon, authenticated;

-- ─── Staff: bloquear / desbloquear ──────────────────────────────────────────
CREATE OR REPLACE FUNCTION public.block_date(p_data date, p_motivo text)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $$
BEGIN
  IF NOT (has_role(auth.uid(), 'atendente'::app_role) OR has_role(auth.uid(), 'admin'::app_role)) THEN
    RAISE EXCEPTION 'not authorized';
  END IF;

  INSERT INTO public.datas_bloqueadas (data, motivo, created_by)
  VALUES (p_data, NULLIF(trim(p_motivo), ''), auth.uid())
  ON CONFLICT (data) DO UPDATE SET motivo = EXCLUDED.motivo;
END;
$$;

CREATE OR REPLACE FUNCTION public.unblock_date(p_data date)
RETURNS void
LANGUAGE plpgsql
SECURITY DEFINER
SET search_path TO 'public'
AS $$
BEGIN
  IF NOT (has_role(auth.uid(), 'atendente'::app_role) OR has_role(auth.uid(), 'admin'::app_role)) THEN
    RAISE EXCEPTION 'not authorized';
  END IF;

  DELETE FROM public.datas_bloqueadas WHERE data = p_data;
END;
$$;

REVOKE EXECUTE ON FUNCTION public.block_date(date, text) FROM PUBLIC, anon;
REVOKE EXECUTE ON FUNCTION public.unblock_date(date) FROM PUBLIC, anon;
GRANT EXECUTE ON FUNCTION public.block_date(date, text) TO authenticated;
GRANT EXECUTE ON FUNCTION public.unblock_date(date) TO authenticated;
