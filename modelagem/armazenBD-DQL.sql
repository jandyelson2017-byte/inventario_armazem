-- =====================================================================
-- script-dql.sql | Investigações e relatórios gerenciais
-- Banco esperado: armazembd (MySQL/InnoDB)
-- Ordem de execução: rode esta investigação antes do DML de saneamento.
-- As linhas de resultado abaixo foram calculadas a partir da carga DML
-- versionada; este ambiente não possui cliente/servidor MySQL para executar
-- as consultas. Confirme os resultados no SGBD antes de aplicar alterações.
-- =====================================================================
USE armazembd;

-- =====================================================================
-- INVESTIGAÇÃO PARA SANEAMENTO (UPDATES)
-- =====================================================================

-- Localizar clientes com pedidos registrados cuja situação ainda precisa
-- ser atualizada para ATIVO após validação operacional.
SELECT c.idcliente, c.nome, c.situacao, COUNT(p.idpedido) AS pedidos_registrados
FROM cliente AS c
INNER JOIN pedido AS p ON p.FK_idcliente = c.idcliente
WHERE c.situacao = 'PENDENTE'
GROUP BY c.idcliente, c.nome, c.situacao
ORDER BY c.idcliente;
-- Resultado encontrado (derivado da carga; confirmar no SGBD):
-- idcliente | nome             | situacao | pedidos_registrados
-- 1         | José Silva       | PENDENTE | 2
-- 2         | Maria Oliveira   | PENDENTE | 1
-- 3         | Pedro Santos     | PENDENTE | 1
-- 4         | Ana Beatriz Lima | PENDENTE | 1
-- 5         | Lucas Ferreira   | PENDENTE | 1

-- Conferir pedidos cujo valor cadastrado é igual à soma dos itens antes de
-- marcar a conferência financeira.
SELECT p.idpedido, p.preço AS valor_pedido,
       SUM(c.qtd_itens * c.preco_unitario) AS valor_itens,
       p.status
FROM pedido AS p
INNER JOIN contem AS c ON c.idpedido = p.idpedido
WHERE p.status = 'PENDENTE'
GROUP BY p.idpedido, p.preço, p.status
HAVING p.preço = SUM(c.qtd_itens * c.preco_unitario)
ORDER BY p.idpedido;
-- Resultado encontrado (derivado da carga; confirmar no SGBD):
-- idpedido | valor_pedido | valor_itens | status
-- 101      | 439.50       | 439.50      | PENDENTE
-- 102      | 380.00       | 380.00      | PENDENTE
-- 103      | 616.00       | 616.00      | PENDENTE
-- 104      | 570.00       | 570.00      | PENDENTE
-- 105      | 614.90       | 614.90      | PENDENTE
-- 106      | 643.80       | 643.80      | PENDENTE

-- Investigar saldo atual, quantidade recebida e unidades vendidas por
-- produto para reconciliar o estoque físico contabilizado.
SELECT pr.idproduto, pr.nome, pr.quantidade AS saldo_atual,
       COALESCE(r.qtd_recebida, 0) AS total_recebido,
       COALESCE(v.qtd_vendida, 0) AS total_vendido,
       COALESCE(r.qtd_recebida, 0) - COALESCE(v.qtd_vendida, 0)
         AS saldo_reconciliado
FROM produto AS pr
LEFT JOIN (
  SELECT FK_idproduto, SUM(qtd_recebida) AS qtd_recebida
  FROM recebe
  GROUP BY FK_idproduto
) AS r ON r.FK_idproduto = pr.idproduto
LEFT JOIN (
  SELECT idproduto, SUM(qtd_itens) AS qtd_vendida
  FROM contem
  GROUP BY idproduto
) AS v ON v.idproduto = pr.idproduto
WHERE pr.quantidade <>
      COALESCE(r.qtd_recebida, 0) - COALESCE(v.qtd_vendida, 0)
ORDER BY pr.idproduto;
-- Resultado encontrado (derivado da carga; confirmar no SGBD):
-- idproduto | nome                              | saldo_atual | recebido | vendido | saldo_reconciliado
-- 1         | Fone de Ouvido Bluetooth          | 200         | 200      | 3       | 197
-- 2         | Carregador USB-C 20W              | 350         | 350      | 3       | 347
-- 3         | Furadeira de Impacto 650W         | 80          | 80       | 2       | 78
-- 4         | Jogo de Chaves de Fenda 12 peças  | 150         | 150      | 2       | 148
-- 5         | Caixa de Papelão 40x30x30 (pct 25)| 120         | 120      | 6       | 114
-- 6         | Fita Adesiva 48mm (caixa 36 un)   | 90          | 90       | 2       | 88
-- 7         | Detergente Neutro 500ml (cx 12)   | 400         | 400      | 7       | 393
-- 8         | Arroz Tipo 1 5kg (fardo 6)        | 60          | 60       | 5       | 55

-- =====================================================================
-- INVESTIGAÇÃO PARA EXPURGO (DELETES)
-- =====================================================================

-- Procurar cadastros de clientes duplicados pelo conjunto de dados
-- identificadores disponível no modelo.
SELECT nome, cep, numero, COUNT(*) AS ocorrencias,
       GROUP_CONCAT(idcliente ORDER BY idcliente) AS ids_encontrados
FROM cliente
GROUP BY nome, cep, numero
HAVING COUNT(*) > 1;
-- Resultado encontrado: 0 linhas (a carga possui cinco cadastros distintos).

-- Investigar pedidos sem itens (possíveis testes incompletos) e contar
-- dependências antes de qualquer expurgo.
SELECT p.idpedido, p.status, COUNT(c.idpedido) AS itens_dependentes
FROM pedido AS p
LEFT JOIN contem AS c ON c.idpedido = p.idpedido
GROUP BY p.idpedido, p.status
HAVING COUNT(c.idpedido) = 0 OR p.status = 'CANCELADO';
-- Resultado encontrado: 0 linhas (os seis pedidos possuem itens e nenhum
-- está marcado como CANCELADO).

-- Procurar e-mail duplicado entre clientes e identificar as linhas-filhas.
SELECT email, COUNT(DISTINCT FK_idcliente) AS clientes,
       GROUP_CONCAT(FK_idcliente ORDER BY FK_idcliente) AS ids_clientes
FROM Cliente_email
GROUP BY email
HAVING COUNT(DISTINCT FK_idcliente) > 1;
-- Resultado encontrado: 0 linhas (não há e-mails compartilhados/duplicados).

-- Decisão de integridade: nenhum registro inválido foi identificado nas
-- investigações acima; portanto não existe ordem filha/pai nem alvo seguro
-- para DELETE nesta carga. Não apagar cadastros ou pedidos válidos para
-- fabricar um expurgo.

-- =====================================================================
-- RELATÓRIOS GERENCIAIS
-- Os comentários de resultado descrevem a saída esperada da carga seed,
-- após executar o saneamento cadastrado em armazemBD-DML.sql.
-- =====================================================================

-- Pergunta: quais produtos compõem cada pedido, quem o comprou e qual o
-- valor de cada linha? Ordena pelos pedidos mais recentes e maior linha.
SELECT p.idpedido, c.nome AS cliente, pr.nome AS produto,
       ct.qtd_itens, ct.preco_unitario,
       ct.qtd_itens * ct.preco_unitario AS valor_linha
FROM pedido AS p
INNER JOIN cliente AS c ON c.idcliente = p.FK_idcliente
INNER JOIN contem AS ct ON ct.idpedido = p.idpedido
INNER JOIN produto AS pr ON pr.idproduto = ct.idproduto
ORDER BY p.idpedido DESC, valor_linha DESC;
-- Resultado esperado:
-- idpedido | cliente          | produto                              | qtd_itens | preco_unitario | valor_linha
-- 106      | José Silva       | Arroz Tipo 1 5kg (fardo 6)           | 3         | 189.00         | 567.00
-- 106      | José Silva       | Detergente Neutro 500ml (cx 12)      | 2         | 38.40          | 76.80
-- 105      | Lucas Ferreira   | Furadeira de Impacto 650W            | 1         | 289.00         | 289.00
-- 105      | Lucas Ferreira   | Caixa de Papelão 40x30x30 (pct 25)   | 2         | 98.00          | 196.00
-- 105      | Lucas Ferreira   | Fone de Ouvido Bluetooth             | 1         | 129.90         | 129.90
-- 104      | Ana Beatriz Lima | Arroz Tipo 1 5kg (fardo 6)           | 2         | 189.00         | 378.00
-- 104      | Ana Beatriz Lima | Detergente Neutro 500ml (cx 12)      | 5         | 38.40          | 192.00
-- 103      | Pedro Santos     | Caixa de Papelão 40x30x30 (pct 25)   | 4         | 98.00          | 392.00
-- 103      | Pedro Santos     | Fita Adesiva 48mm (caixa 36 un)      | 2         | 112.00         | 224.00
-- 102      | Maria Oliveira   | Furadeira de Impacto 650W            | 1         | 289.00         | 289.00
-- 102      | Maria Oliveira   | Jogo de Chaves de Fenda 12 peças     | 2         | 45.50          | 91.00
-- 101      | José Silva       | Fone de Ouvido Bluetooth             | 2         | 129.90         | 259.80
-- 101      | José Silva       | Carregador USB-C 20W                 | 3         | 59.90          | 179.70

-- Pergunta: quais produtos nunca tiveram saída em pedido? Um
-- resultado vazio confirma que todos os produtos do catálogo tiveram venda.
SELECT pr.idproduto, pr.nome, pr.categoria
FROM produto AS pr
LEFT JOIN contem AS ct ON ct.idproduto = pr.idproduto
LEFT JOIN pedido AS p ON p.idpedido = ct.idpedido
WHERE p.idpedido IS NULL
ORDER BY pr.nome;
-- Resultado esperado: 0 linhas (todos os oito produtos aparecem em contem).

-- Pergunta: quanto foi faturado e quantos pedidos incluíram cada categoria?
SELECT pr.categoria,
       COUNT(DISTINCT p.idpedido) AS quantidade_pedidos,
       SUM(ct.qtd_itens * ct.preco_unitario) AS total_faturado,
       AVG(ct.qtd_itens * ct.preco_unitario) AS valor_medio_linha
FROM produto AS pr
INNER JOIN contem AS ct ON ct.idproduto = pr.idproduto
INNER JOIN pedido AS p ON p.idpedido = ct.idpedido
GROUP BY pr.categoria
ORDER BY total_faturado DESC;
-- Resultado esperado:
-- categoria          | quantidade_pedidos | total_faturado | valor_medio_linha
-- Alimentos          | 2                  | 945.00         | 472.50
-- Embalagens         | 2                  | 812.00         | 203.00
-- Ferramentas        | 2                  | 669.00         | 223.00
-- Eletrônicos        | 2                  | 569.40         | 142.35
-- Higiene e Limpeza  | 2                  | 268.80         | 134.40