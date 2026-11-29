-- Perfis (roles) de acesso do banco loja_virtual
-- Executar como root, depois de schema_completo.sql e 07_indices_e_alteracoes.sql.
-- ATENCAO: este arquivo NAO contem senhas. Crie os usuarios reais fora do repositório
-- (veja os exemplos comentados no final) e nunca publique senhas no Git.

CREATE ROLE IF NOT EXISTS role_dba, role_desenvolvedor, role_aplicacao,
                          role_atendimento, role_analista, role_backup;

-- ---------------------------------------------------------------
-- role_dba: administração completa do banco da loja
-- ---------------------------------------------------------------
GRANT ALL PRIVILEGES ON loja_virtual.* TO role_dba;

-- ---------------------------------------------------------------
-- role_desenvolvedor: apenas para os ambientes de desenvolvimento e homologação
-- (NUNCA conceder em produção)
-- ---------------------------------------------------------------
GRANT SELECT, INSERT, UPDATE, DELETE, CREATE, ALTER, DROP, INDEX, REFERENCES,
      CREATE VIEW, SHOW VIEW, CREATE ROUTINE, ALTER ROUTINE, EXECUTE, TRIGGER
  ON loja_virtual.* TO role_desenvolvedor;

-- ---------------------------------------------------------------
-- role_aplicacao: conta de serviço da aplicação.
-- Mexe em estoque e itens somente pelas procedures (que rodam com os
-- privilégios do definidor), por isso não recebe UPDATE/DELETE nessas tabelas.
-- ---------------------------------------------------------------
GRANT SELECT, INSERT ON loja_virtual.clientes TO role_aplicacao;
GRANT UPDATE (nome, email, telefone) ON loja_virtual.clientes TO role_aplicacao;
GRANT SELECT, INSERT ON loja_virtual.pedidos TO role_aplicacao;
GRANT SELECT ON loja_virtual.categorias TO role_aplicacao;
GRANT SELECT ON loja_virtual.produtos TO role_aplicacao;
GRANT SELECT ON loja_virtual.itens_pedido TO role_aplicacao;
GRANT SELECT ON loja_virtual.vw_pedidos_detalhados TO role_aplicacao;
GRANT EXECUTE ON loja_virtual.* TO role_aplicacao;

-- ---------------------------------------------------------------
-- role_atendimento: equipe de suporte ao cliente
-- ---------------------------------------------------------------
GRANT SELECT ON loja_virtual.clientes TO role_atendimento;
GRANT UPDATE (nome, telefone) ON loja_virtual.clientes TO role_atendimento;
GRANT SELECT ON loja_virtual.categorias TO role_atendimento;
GRANT SELECT ON loja_virtual.produtos TO role_atendimento;
GRANT SELECT ON loja_virtual.pedidos TO role_atendimento;
GRANT SELECT ON loja_virtual.itens_pedido TO role_atendimento;
GRANT SELECT ON loja_virtual.log_status_pedido TO role_atendimento;
GRANT SELECT ON loja_virtual.vw_pedidos_detalhados TO role_atendimento;
GRANT SELECT ON loja_virtual.vw_estoque_baixo TO role_atendimento;
GRANT EXECUTE ON PROCEDURE loja_virtual.sp_adicionar_item TO role_atendimento;
GRANT EXECUTE ON PROCEDURE loja_virtual.sp_atualizar_status TO role_atendimento;

-- ---------------------------------------------------------------
-- role_analista: relatórios SEM acesso a dados pessoais (LGPD: minimização).
-- Não vê a tabela clientes nem a view que mostra nome e e-mail.
-- ---------------------------------------------------------------
GRANT SELECT ON loja_virtual.categorias TO role_analista;
GRANT SELECT ON loja_virtual.produtos TO role_analista;
GRANT SELECT ON loja_virtual.itens_pedido TO role_analista;
GRANT SELECT (id_pedido, id_cliente, data_pedido, status) ON loja_virtual.pedidos TO role_analista;
GRANT SELECT ON loja_virtual.vw_estoque_baixo TO role_analista;
GRANT SELECT ON loja_virtual.vw_vendas_por_categoria TO role_analista;
GRANT EXECUTE ON PROCEDURE loja_virtual.sp_relatorio_vendas TO role_analista;
GRANT EXECUTE ON FUNCTION loja_virtual.fn_total_pedido TO role_analista;

-- ---------------------------------------------------------------
-- role_backup: conta usada pelo mysqldump (somente leitura)
-- ---------------------------------------------------------------
GRANT SELECT, SHOW VIEW, TRIGGER, EVENT, LOCK TABLES ON loja_virtual.* TO role_backup;
GRANT RELOAD, REPLICATION CLIENT, SHOW_ROUTINE ON *.* TO role_backup;

-- ---------------------------------------------------------------
-- Conferência
-- ---------------------------------------------------------------
-- SHOW GRANTS FOR role_analista;
-- SELECT * FROM mysql.role_edges;

-- ---------------------------------------------------------------
-- Exemplos de criação de usuários (NÃO executar com senha de exemplo; troque <SENHA_FORTE>):
--
-- CREATE USER 'ana.analista'@'localhost' IDENTIFIED BY '<SENHA_FORTE>'
--   PASSWORD EXPIRE INTERVAL 90 DAY
--   PASSWORD HISTORY 5 PASSWORD REUSE INTERVAL 365 DAY
--   FAILED_LOGIN_ATTEMPTS 5 PASSWORD_LOCK_TIME 1;
-- GRANT role_analista TO 'ana.analista'@'localhost';
-- SET DEFAULT ROLE role_analista TO 'ana.analista'@'localhost';
-- ---------------------------------------------------------------
