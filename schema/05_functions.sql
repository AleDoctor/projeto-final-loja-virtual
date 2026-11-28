-- Funções do banco loja_virtual
USE loja_virtual;

DROP FUNCTION IF EXISTS fn_total_pedido;

DELIMITER $$

-- Retorna o valor total de um pedido (soma de quantidade x preço unitário).
-- Retorna 0 se o pedido não tiver itens ou não existir.
CREATE FUNCTION fn_total_pedido(p_id_pedido INT UNSIGNED)
RETURNS DECIMAL(10,2)
READS SQL DATA
BEGIN
  DECLARE v_total DECIMAL(10,2);

  SELECT COALESCE(SUM(quantidade * preco_unitario), 0)
    INTO v_total
    FROM itens_pedido
   WHERE id_pedido = p_id_pedido;

  RETURN v_total;
END$$

DELIMITER ;
