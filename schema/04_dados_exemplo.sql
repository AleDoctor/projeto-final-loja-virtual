-- Dados de exemplo (opcional) para testar views e procedures
USE loja_virtual;

INSERT INTO categorias (nome) VALUES ('Eletrônicos'), ('Livros'), ('Papelaria');

INSERT INTO clientes (nome, email, telefone) VALUES
  ('Ana Souza',  'ana@email.com',  '12999990001'),
  ('Bruno Lima', 'bruno@email.com','12999990002');

INSERT INTO produtos (id_categoria, nome, preco, estoque) VALUES
  (1, 'Fone de ouvido', 89.90, 20),
  (1, 'Mouse sem fio',  59.90, 4),
  (2, 'Livro de SQL',   74.50, 10),
  (3, 'Caderno 200 folhas', 18.00, 50);

INSERT INTO pedidos (id_cliente) VALUES (1), (2);

CALL sp_adicionar_item(1, 1, 2);
CALL sp_adicionar_item(1, 3, 1);
CALL sp_adicionar_item(2, 4, 5);
CALL sp_atualizar_status(1, 'PAGO');
