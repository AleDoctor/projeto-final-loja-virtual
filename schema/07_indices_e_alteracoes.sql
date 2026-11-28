-- Alterações do modelo físico (ALTER TABLE): índices de desempenho e uma constraint extra.
-- Executar UMA vez, depois de schema_completo.sql (e, se quiser, dos dados de exemplo).
-- Rodar de novo gera o erro "Duplicate key name", que é inofensivo.
USE loja_virtual;

-- 1) Apoia a view vw_estoque_baixo (WHERE ativo = 1 AND estoque <= 5):
--    igualdade em "ativo" primeiro, faixa em "estoque" depois.
ALTER TABLE produtos
  ADD INDEX idx_produtos_ativo_estoque (ativo, estoque);

-- 2) Busca de clientes pelo nome.
ALTER TABLE clientes
  ADD INDEX idx_clientes_nome (nome);

-- 3) Listagem de pedidos por status em ordem de data (ex.: pedidos ABERTOS mais antigos).
ALTER TABLE pedidos
  ADD INDEX idx_pedidos_status_data (status, data_pedido);

-- 4) Histórico de um pedido em ordem cronológica.
--    O índice composto atende também as buscas só por id_pedido,
--    então o índice simples anterior passa a ser redundante e é removido na mesma instrução.
ALTER TABLE log_status_pedido
  DROP INDEX idx_log_pedido,
  ADD INDEX idx_log_pedido_data (id_pedido, alterado_em);

-- 5) Validação do formato básico do e-mail (algo@dominio.ext).
--    Exige que as linhas já existentes estejam de acordo.
ALTER TABLE clientes
  ADD CONSTRAINT ck_clientes_email CHECK (email LIKE '%_@_%._%');

-- ---------------------------------------------------------------
-- Reversão (desfazer as alterações acima):
--   ALTER TABLE produtos DROP INDEX idx_produtos_ativo_estoque;
--   ALTER TABLE clientes DROP INDEX idx_clientes_nome;
--   ALTER TABLE pedidos DROP INDEX idx_pedidos_status_data;
--   ALTER TABLE log_status_pedido DROP INDEX idx_log_pedido_data, ADD INDEX idx_log_pedido (id_pedido);
--   ALTER TABLE clientes DROP CHECK ck_clientes_email;
-- ---------------------------------------------------------------
