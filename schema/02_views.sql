-- Views do banco loja_virtual
USE loja_virtual;

-- Pedidos com nome do cliente e valor total
CREATE OR REPLACE VIEW vw_pedidos_detalhados AS
SELECT p.id_pedido,
       p.data_pedido,
       p.status,
       c.id_cliente,
       c.nome  AS cliente,
       c.email AS email_cliente,
       COALESCE(SUM(i.quantidade * i.preco_unitario), 0) AS valor_total
FROM pedidos p
JOIN clientes c ON c.id_cliente = p.id_cliente
LEFT JOIN itens_pedido i ON i.id_pedido = p.id_pedido
GROUP BY p.id_pedido, p.data_pedido, p.status, c.id_cliente, c.nome, c.email;

-- Produtos ativos com estoque baixo (5 unidades ou menos)
CREATE OR REPLACE VIEW vw_estoque_baixo AS
SELECT pr.id_produto,
       pr.nome AS produto,
       ca.nome AS categoria,
       pr.estoque
FROM produtos pr
JOIN categorias ca ON ca.id_categoria = pr.id_categoria
WHERE pr.ativo = 1
  AND pr.estoque <= 5;

-- Faturamento por categoria (ignora pedidos cancelados)
CREATE OR REPLACE VIEW vw_vendas_por_categoria AS
SELECT ca.id_categoria,
       ca.nome AS categoria,
       SUM(i.quantidade) AS unidades_vendidas,
       SUM(i.quantidade * i.preco_unitario) AS faturamento
FROM itens_pedido i
JOIN pedidos p     ON p.id_pedido = i.id_pedido
JOIN produtos pr   ON pr.id_produto = i.id_produto
JOIN categorias ca ON ca.id_categoria = pr.id_categoria
WHERE p.status <> 'CANCELADO'
GROUP BY ca.id_categoria, ca.nome;
