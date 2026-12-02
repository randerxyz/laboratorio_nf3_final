# Relatório NF3 — Loja Cerrado

> **observação sobre o desenvolvimento:** o projeto foi desenvolvido e organizado pelo vs code. durante o processo, realizei as alterações e os testes diretamente no ambiente de desenvolvimento, deixando o envio ao github para a etapa final. por isso, o repositório possui apenas um commit, que reúne a versão final do trabalho.

**Equipe:** Lucas Rander  
**Contribuições:** Responsável pelo desenvolvimento e execução de todas as etapas do trabalho.  
**Data:** 01/12/2026  
**Versão do MySQL:** 8.0.46  
**Último commit:** `c4cf1960d7b867363b0e88012e08914075fb243e`

## Modelagem e normalização

Um cliente pode ter vários pedidos, mas cada pedido pertence a apenas um cliente. PEDIDO e PRODUTO se relacionam pela tabela ITEM, que registra a quantidade e o preço de cada produto. Um cliente também pode ter vários endereços de entrega.

As chaves principais são `cid`, `pid` e `rid`. A tabela PEDIDO usa `cid` como chave estrangeira, enquanto ITEM e ENDERECO_ENTREGA usam chaves compostas. O endereço depende do cliente para ser identificado, por isso é uma entidade fraca. Já PEDIDO é uma entidade forte.

Dependências funcionais principais:
- `cid → nome, cidade`
- `pid → cid, status`
- `rid → descricao, categoria`
- `(pid,rid) → qtd, preco`
- `(cid,seq) → logradouro`

CLIENTE_PF e CLIENTE_PJ usam a mesma chave do cliente. As chaves estrangeiras garantem que o cliente exista, mas é preciso uma validação extra para evitar cadastros incompletos ou nos dois tipos ao mesmo tempo.

**Normalização:**
- **1FN:** cada campo guarda um valor, sem listas dentro da mesma coluna.
- **2FN:** ALUNO e CURSO ficam separados de MATRICULA, pois seus dados dependem apenas de parte da chave.
- **3FN:** os dados de CLIENTE ficam separados dos dados de PEDIDO, evitando dependências indiretas.
- **BCNF:** ALOCACAO é dividida em duas tabelas para corrigir a dependência causada pelo professor. A regra de aluno e disciplina ainda precisa de validação.

Os preços usam `DECIMAL(10,2)` para evitar erros de arredondamento. Também foram usados tipos inteiros para as chaves, `NOT NULL` nos campos obrigatórios e InnoDB para transações e chaves estrangeiras. Charset e collation controlam o armazenamento e a comparação dos textos.

## Consultas

As consultas serviram para buscar e relacionar informações. Os clientes de Catalão são Ana, Carla e Eva. O INNER JOIN retorna cinco registros, e Eva não tem pedidos.

No LEFT JOIN, colocar o filtro no `ON` mantém todos os clientes. Se ele ficar no `WHERE`, clientes sem pedidos concluídos são excluídos. Os pedidos concluídos acima de R$ 500 são o 104 e o 103. Juntos, os pedidos concluídos somam R$ 2.420,00, com ticket médio de R$ 806,67.

`WHERE` filtra linhas antes do agrupamento, e `HAVING` filtra os grupos depois do `GROUP BY`. `EXISTS` verifica se há resultados na subconsulta, enquanto `IN` compara valores. `NOT EXISTS` evita problemas que podem acontecer com `NULL` no `NOT IN`.

Para mostrar clientes sem pedidos concluídos, usei `LEFT JOIN` com `COALESCE`. O ticket médio é calculado depois de somar os itens de cada pedido, dando o mesmo peso a cada pedido.

Na álgebra relacional, seleção filtra linhas, projeção escolhe colunas, junção combina tabelas e diferença mostra o que existe em uma relação, mas não em outra. No SQL, podem existir linhas duplicadas.

No Python, os parâmetros enviados pelo driver tratam a entrada como dado, evitando que ela seja executada como SQL. O teste de possível injeção não alterou a consulta. Também foram usados CTEs, funções de janela, `CASE`, `COALESCE` e `UNION`/`UNION ALL` para organizar e combinar resultados.

A procedure é uma rotina salva no banco e pode receber parâmetros. Já a consulta enviada pelo driver é executada pela aplicação. O `DELIMITER` ajuda o cliente MySQL a identificar o fim da procedure.

## Administração

Foi usado o índice composto `(cid,status,criado_em,id)`. Para avaliar o resultado, é preciso comparar o plano de execução e o tempo antes e depois. Não informei um percentual de ganho porque isso depende dos testes no ambiente. A ordem das colunas importa, e os índices, apesar de acelerar consultas, também aumentam o custo das alterações nos dados.

A view `V_VENDAS_CONCLUIDAS` mostra os pedidos concluídos e seus totais, sem exibir CPF ou endereço. Ela armazena a consulta, não uma cópia dos dados.

O trigger `AFTER UPDATE` registra as mudanças no saldo usando `OLD` e `NEW`. Como a auditoria usa InnoDB, o registro também é desfeito se a transação receber `ROLLBACK`.

O `CHECK` valida regras simples da própria linha, enquanto o trigger executa ações automáticas. A aplicação também pode validar regras do processo. A conta de leitura deve ter apenas os acessos necessários: pode consultar produtos e a view, mas não o CPF. Autenticação identifica o usuário; autorização define o que ele pode fazer.

## Transações

Os princípios ACID aparecem na operação de reserva:
- **Atomicidade:** atualizar o saldo e registrar a reserva como uma única operação.
- **Consistência:** manter as regras do banco e do negócio.
- **Isolamento:** controlar a interferência entre transações simultâneas.
- **Durabilidade:** manter os dados confirmados mesmo após reinicialização, conforme as garantias do armazenamento.

| Cenário | Ordem A/B | Resultado observado | Causa | Correção |
|---|---|---|---|---|
| Leitura suja | A altera sem confirmar; B consulta; A desfaz | Em READ UNCOMMITTED, B pode ver o valor não confirmado; em READ COMMITTED, não | Leitura de alteração ainda não confirmada | Usar nível de isolamento adequado |
| Não repetível | A lê; B altera e confirma; A lê novamente | Em READ COMMITTED, A pode ver valores diferentes; em REPEATABLE READ, a leitura consistente mantém o snapshot | Outra transação confirmou uma alteração entre as leituras | Usar REPEATABLE READ quando necessário |
| Fantasma | A consulta; B insere e confirma linha que atende ao filtro; A consulta novamente | Em READ COMMITTED, a nova linha pode aparecer; em REPEATABLE READ, a leitura consistente mantém o snapshot | O conjunto de linhas que atende ao filtro mudou | Usar snapshot ou bloqueios de intervalo quando a operação exigir |
| Atualização perdida | A e B leem saldo 10 e ambas gravam saldo 9 | Uma das atualizações é perdida; o resultado fica 9 em vez de 8 | As duas aplicações calcularam com o mesmo valor antigo | Atualizar no banco (`saldo = saldo - 1`) com condição de saldo suficiente e conferir `ROW_COUNT()` |
| Bloqueio | A executa `SELECT ... FOR UPDATE`; B tenta alterar a mesma linha | B aguarda A confirmar ou desfazer | A mantém um bloqueio exclusivo sobre a linha | Manter transações curtas e confirmar ou desfazer corretamente |
| Deadlock | A bloqueia uma linha e B bloqueia outra; depois cada uma tenta a linha da outra | O InnoDB detecta o ciclo e cancela uma das transações | As sessões adquiriram bloqueios em ordem inversa | Acessar registros sempre na mesma ordem e repetir a transação cancelada com limite |

Starvation acontece quando uma transação fica esperando várias vezes e não consegue avançar. Já o MVCC mantém versões dos dados para permitir leituras consistentes sem necessariamente bloquear quem está escrevendo.

## Recuperação

O backup inclui a base `loja_cerrado`. A restauração cria outra base e mantém a original intacta. Na cópia, os valores de referência são cinco clientes, nove itens e total de R$ 4.220,00, considerando todos os pedidos. Só os concluídos somam R$ 2.420,00.

O checksum ajuda a verificar se o arquivo de backup está íntegro, mas não garante sozinho que a restauração ficou correta. Por isso, também é necessário conferir os registros e as quantidades. Um teste é criar um registro depois do backup e confirmar que ele não aparece ao restaurar a cópia antiga.

Como meta para o laboratório, defini RPO de até 24 horas e RTO de até 4 horas. O RPO indica quanto dado pode ser perdido, e o RTO, quanto tempo pode levar a recuperação. Os backups devem ficar protegidos e em local separado. Também é importante testar a restauração e guardar os arquivos e configurações necessários.

## Modelos e distribuição

No particionamento, os dados são divididos; na replicação, são mantidas cópias em outros locais. No exercício, `cid % 2` separa os clientes entre IDs pares e ímpares. Para chegar ao total geral, é preciso somar os resultados das partições. Se uma delas falhar, o resultado será parcial.

Na réplica assíncrona, as alterações podem demorar para chegar à cópia. Assim, uma consulta feita logo após uma gravação pode mostrar dados antigos. Quando é necessário ver a alteração imediatamente, a leitura deve ser feita no primário. Operações entre partições também precisam de coordenação.

O exemplo com ZODB mostra um banco orientado a objetos. Os objetos mantêm identidade e referências, e os dados continuam salvos após o `commit`. Esse exemplo é local, não distribuído.

O JSON permite armazenar documentos com campos variados. Grafos representam entidades como vértices e relações como arestas. O Redis trabalha com pares de chave e valor e permite definir expiração. Cada modelo atende a uma necessidade: o relacional facilita integridade e junções; objetos mantêm referências; documentos aceitam estruturas flexíveis; chave-valor permite buscas diretas; e grafos facilitam consultas de relacionamentos. O exercício foi feito no MySQL, não em bancos nativos desses modelos.

## Limitações e autoria

Os resultados devem ser conferidos com os testes feitos no ambiente. A simulação de distribuição usa arquivos locais, então não testa rede, failover ou transações distribuídas reais. Reiniciar o contêiner também não comprova recuperação de uma falha física.

**Autoria:** Lucas Rander — desenvolvimento e execução das atividades do projeto.  
**Evidências:** anexar ou indicar os prints e arquivos de saída realmente gerados durante os testes.  
Não incluir senhas, arquivos `.env` ou credenciais no repositório.
