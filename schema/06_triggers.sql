-- Triggers do banco loja_virtual
USE loja_virtual;

DROP TRIGGER IF EXISTS trg_pedidos_log_status;

DELIMITER $$

-- Registra no histórico toda mudança de status de um pedido
CREATE TRIGGER trg_pedidos_log_status
AFTER UPDATE ON pedidos
FOR EACH ROW
BEGIN
  IF NOT (OLD.status <=> NEW.status) THEN
    INSERT INTO log_status_pedido (id_pedido, status_anterior, status_novo)
    VALUES (OLD.id_pedido, OLD.status, NEW.status);
  END IF;
END$$

DELIMITER ;
