-- Procedures do banco loja_virtual
USE loja_virtual;

DROP PROCEDURE IF EXISTS sp_adicionar_item;
DROP PROCEDURE IF EXISTS sp_atualizar_status;
DROP PROCEDURE IF EXISTS sp_relatorio_vendas;

DELIMITER $$

-- Adiciona um produto a um pedido aberto e baixa o estoque
CREATE PROCEDURE sp_adicionar_item(
  IN p_id_pedido  INT UNSIGNED,
  IN p_id_produto INT UNSIGNED,
  IN p_quantidade INT
)
BEGIN
  DECLARE v_estoque INT;
  DECLARE v_preco   DECIMAL(10,2);
  DECLARE v_status  VARCHAR(20);

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  IF p_quantidade <= 0 THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Quantidade deve ser maior que zero';
  END IF;

  START TRANSACTION;

  SELECT status INTO v_status FROM pedidos WHERE id_pedido = p_id_pedido FOR UPDATE;
  IF v_status IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Pedido não encontrado';
  END IF;
  IF v_status <> 'ABERTO' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Só é possível alterar pedidos ABERTOS';
  END IF;

  SELECT estoque, preco INTO v_estoque, v_preco
  FROM produtos WHERE id_produto = p_id_produto AND ativo = 1 FOR UPDATE;
  IF v_estoque IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Produto não encontrado ou inativo';
  END IF;
  IF v_estoque < p_quantidade THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Estoque insuficiente';
  END IF;

  INSERT INTO itens_pedido (id_pedido, id_produto, quantidade, preco_unitario)
  VALUES (p_id_pedido, p_id_produto, p_quantidade, v_preco)
  ON DUPLICATE KEY UPDATE quantidade = quantidade + VALUES(quantidade);

  UPDATE produtos SET estoque = estoque - p_quantidade WHERE id_produto = p_id_produto;

  COMMIT;
END$$

-- Atualiza o status do pedido; se cancelar, devolve os itens ao estoque
CREATE PROCEDURE sp_atualizar_status(
  IN p_id_pedido INT UNSIGNED,
  IN p_novo_status VARCHAR(20)
)
BEGIN
  DECLARE v_status_atual VARCHAR(20);

  DECLARE EXIT HANDLER FOR SQLEXCEPTION
  BEGIN
    ROLLBACK;
    RESIGNAL;
  END;

  IF p_novo_status NOT IN ('ABERTO','PAGO','ENVIADO','CANCELADO') THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Status inválido';
  END IF;

  START TRANSACTION;

  SELECT status INTO v_status_atual FROM pedidos WHERE id_pedido = p_id_pedido FOR UPDATE;
  IF v_status_atual IS NULL THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Pedido não encontrado';
  END IF;
  IF v_status_atual = 'CANCELADO' THEN
    SIGNAL SQLSTATE '45000' SET MESSAGE_TEXT = 'Pedido cancelado não pode ser alterado';
  END IF;

  IF p_novo_status = 'CANCELADO' THEN
    UPDATE produtos pr
    JOIN itens_pedido i ON i.id_produto = pr.id_produto
    SET pr.estoque = pr.estoque + i.quantidade
    WHERE i.id_pedido = p_id_pedido;
  END IF;

  UPDATE pedidos SET status = p_novo_status WHERE id_pedido = p_id_pedido;

  COMMIT;
END$$

-- Relatório de vendas por dia em um período
CREATE PROCEDURE sp_relatorio_vendas(
  IN p_inicio DATE,
  IN p_fim    DATE
)
BEGIN
  SELECT DATE(p.data_pedido) AS dia,
         COUNT(DISTINCT p.id_pedido) AS pedidos,
         SUM(i.quantidade * i.preco_unitario) AS faturamento
  FROM pedidos p
  JOIN itens_pedido i ON i.id_pedido = p.id_pedido
  WHERE p.status <> 'CANCELADO'
    AND DATE(p.data_pedido) BETWEEN p_inicio AND p_fim
  GROUP BY DATE(p.data_pedido)
  ORDER BY dia;
END$$

DELIMITER ;
