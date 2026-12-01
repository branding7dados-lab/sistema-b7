-- 5.23.9 — DIREÇÃO VISUAL POR SLIDE DO CARROSSEL
-- Na Linha Editorial, cada slide de um carrossel ganha o campo "Direção visual" (como os stories já têm).
-- Só uma coluna de texto nova; nenhuma permissão ou regra de acesso muda (vale a mesma de slides).
-- Pode rodar mais de uma vez.
alter table public.slides add column if not exists direcao_visual text not null default '';
