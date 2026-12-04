# Relatório NF3 — Loja Cerrado

> **Observação sobre o desenvolvimento e as evidências:** o projeto foi desenvolvido e organizado pelo VS Code. Os testes descritos neste relatório foram executados no GitHub Codespaces em 03/12/2026 (MySQL 8.4.13, com Docker), e as saídas reais foram versionadas em `docs/resultados/`, com índice em [`evidencias.md`](evidencias.md). A primeira versão deste relatório (01/12/2026) indicava as evidências sem anexá-las; esta versão corrige isso.

**Equipe:** Lucas Rander  
**Contribuições:** Responsável pelo desenvolvimento e execução de todas as etapas do trabalho.  
**Data:** 01/12/2026 (versão inicial); testes executados em 03/12/2026; atualizado em 04/12/2026  
**Versão do MySQL:** 8.4.13  
**Commit com as saídas dos testes:** `0796d38`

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
- **BCNF:** ALOCACAO é dividida em duas tabelas para corrigir a dependência causada pelo professor. A regra de aluno e disciplina ainda precisa de validação: no teste, o `INSERT` de `Ana` com um segundo professor da mesma disciplina foi aceito pela decomposição.

A resolução completa de cada caso (chaves candidatas, dependências, DDL e consultas de reconstrução) está em [`normalizacao.md`](normalizacao.md), com a saída em [`resultados/normalizacao.txt`](resultados/normalizacao.txt).

Os preços usam `DECIMAL(10,2)` para evitar erros de arredondamento. Também foram usados tipos inteiros para as chaves, `NOT NULL` nos campos obrigatórios e InnoDB para transações e chaves estrangeiras. Charset e collation controlam o armazenamento e a comparação dos textos.

## Consultas

As consultas serviram para buscar e relacionar informações. Os clientes de Catalão são Ana, Carla e Eva. O INNER JOIN retorna cinco registros, e Eva não tem pedidos.

No LEFT JOIN, colocar o filtro no `ON` mantém todos os clientes. Se ele ficar no `WHERE`, clientes sem pedidos concluídos são excluídos. Os pedidos concluídos acima de R$ 500 são o 104 e o 103. Juntos, os pedidos concluídos somam R$ 2.420,00, com ticket médio de R$ 806,67.

`WHERE` filtra linhas antes do agrupamento, e `HAVING` filtra os grupos depois do `GROUP BY`. `EXISTS` verifica se há resultados na subconsulta, enquanto `IN` compara valores. `NOT EXISTS` evita problemas que podem acontecer com `NULL` no `NOT IN` (no teste, o `NOT IN` com `NULL` devolveu `NULL`). Saídas em [`resultados/consultas.txt`](resultados/consultas.txt) e [`resultados/complementos.txt`](resultados/complementos.txt).

Para mostrar clientes sem pedidos concluídos, usei `LEFT JOIN` com `COALESCE`. O ticket médio é calculado depois de somar os itens de cada pedido, dando o mesmo peso a cada pedido.

Na álgebra relacional, seleção filtra linhas, projeção escolhe colunas, junção combina tabelas e diferença mostra o que existe em uma relação, mas não em outra. No SQL, podem existir linhas duplicadas.

No Python, os parâmetros enviados pelo driver tratam a entrada como dado, evitando que ela seja executada como SQL. O teste de possível injeção (cidade `' OR 1=1 -- `) não alterou a consulta: nenhuma linha foi devolvida, enquanto a cidade `Catalao` devolveu Ana, Carla e Eva ([`python_normal.txt`](resultados/python_normal.txt) e [`python_injecao.txt`](resultados/python_injecao.txt)). Também foram usados CTEs, funções de janela, `CASE`, `COALESCE` e `UNION`/`UNION ALL` para organizar e combinar resultados.

A procedure é uma rotina salva no banco e pode receber parâmetros. Já a consulta enviada pelo driver é executada pela aplicação. O `DELIMITER` ajuda o cliente MySQL a identificar o fim da procedure.

## Administração

Foi usado o índice composto `(cid,status,criado_em,id)`. Na consulta por `cid=42` e `status='CONCLUIDO'` em `PEDIDO_MASSA` (100.000 linhas), o plano antes do índice foi uma varredura da tabela (100.000 linhas lidas, com filtro e ordenação, cerca de 23,3 ms). Depois do índice, passou a ser uma busca pelo índice (*covering index lookup*, 33 linhas lidas, sem ordenação, cerca de 0,02 ms). Esses tempos vêm de uma única execução neste ambiente, por isso não informo um percentual de ganho geral; o que importa é a mudança do plano (de 100.000 linhas para 33). Saída em [`resultados/indices.txt`](resultados/indices.txt). A ordem das colunas importa, e os índices, apesar de acelerar consultas, também aumentam o custo das alterações nos dados.

A view `V_VENDAS_CONCLUIDAS` mostra os pedidos concluídos e seus totais, sem exibir CPF ou endereço. Ela armazena a consulta, não uma cópia dos dados.

O trigger `AFTER UPDATE` registra as mudanças no saldo usando `OLD` e `NEW`. Como a auditoria usa InnoDB, o registro também é desfeito se a transação receber `ROLLBACK`.

O `CHECK` valida regras simples da própria linha, enquanto o trigger executa ações automáticas. A aplicação também pode validar regras do processo. A conta de leitura deve ter apenas os acessos necessários: pode consultar produtos e a view, mas não o CPF (no teste, a consulta ao CPF foi negada com `ERROR 1142`; saídas em [`leitor_ok.txt`](resultados/leitor_ok.txt) e [`leitor_negado.txt`](resultados/leitor_negado.txt)). Autenticação identifica o usuário; autorização define o que ele pode fazer.

## Transações

Os princípios ACID aparecem na operação de reserva:
- **Atomicidade:** atualizar o saldo e registrar a reserva como uma única operação.
- **Consistência:** manter as regras do banco e do negócio.
- **Isolamento:** controlar a interferência entre transações simultâneas.
- **Durabilidade:** manter os dados confirmados mesmo após reinicialização, conforme as garantias do armazenamento.

| Cenário | Ordem A/B | Resultado observado | Causa | Correção |
|---|---|---|---|---|
| Leitura suja | A altera sem confirmar; B consulta; A desfaz | Em READ UNCOMMITTED, B leu 99 (não confirmado) e, após o `ROLLBACK` de A, leu 10; em READ COMMITTED, B leu 10 | Leitura de alteração ainda não confirmada | Usar nível de isolamento adequado |
| Não repetível | A lê; B altera e confirma; A lê novamente | Em READ COMMITTED, A leu 10 e depois 15; em REPEATABLE READ, A leu 10 nas duas leituras (snapshot mantido) | Outra transação confirmou uma alteração entre as leituras | Usar REPEATABLE READ quando necessário |
| Fantasma | A consulta; B insere e confirma linha que atende ao filtro; A consulta novamente | Em READ COMMITTED, A viu 30, 40 e depois 30, 40, 99; em REPEATABLE READ, A viu só 30 e 40 nas duas consultas | O conjunto de linhas que atende ao filtro mudou | Usar snapshot ou bloqueios de intervalo quando a operação exigir |
| Atualização perdida | A e B leem saldo 10 e ambas gravam saldo 9 | A gravou 9 (`Changed: 1`), B gravou 9 (`Changed: 0`); o saldo ficou 9 em vez de 8 | As duas aplicações calcularam com o mesmo valor antigo | Atualizar no banco (`saldo = saldo - 1`) com condição de saldo suficiente e conferir `ROW_COUNT()` (com isso, o saldo final foi 8) |
| Bloqueio | A executa `SELECT ... FOR UPDATE`; B tenta alterar a mesma linha | O `UPDATE` de B esperou 5,03 s e só terminou depois do `COMMIT` de A | A mantém um bloqueio exclusivo sobre a linha | Manter transações curtas e confirmar ou desfazer corretamente |
| Deadlock | A bloqueia uma linha e B bloqueia outra; depois cada uma tenta a linha da outra | B recebeu `ERROR 1213 (40001): Deadlock found`; o InnoDB cancelou a transação de B | As sessões adquiriram bloqueios em ordem inversa | Acessar registros sempre na mesma ordem e repetir a transação cancelada com limite |

Comandos, valores e o relatório do InnoDB estão em [`concorrencia.md`](concorrencia.md).

Starvation acontece quando uma transação fica esperando várias vezes e não consegue avançar. Já o MVCC mantém versões dos dados para permitir leituras consistentes sem necessariamente bloquear quem está escrevendo.

## Recuperação

O backup inclui a base `loja_cerrado`. A restauração cria outra base e mantém a original intacta. Na cópia, os valores de referência são cinco clientes, nove itens e total de R$ 4.220,00, considerando todos os pedidos. Na restauração executada, o checksum conferiu (`OK`) e a base restaurada teve 5 clientes, 9 itens e total de 4220.00 ([`backup.txt`](resultados/backup.txt) e [`restauracao.txt`](resultados/restauracao.txt)). Só os concluídos somam R$ 2.420,00.

O checksum ajuda a verificar se o arquivo de backup está íntegro, mas não garante sozinho que a restauração ficou correta. Por isso, também é necessário conferir os registros e as quantidades. Um teste é criar um registro depois do backup e confirmar que ele não aparece ao restaurar a cópia antiga.

Como meta para o laboratório, defini RPO de até 24 horas e RTO de até 4 horas. O RPO indica quanto dado pode ser perdido, e o RTO, quanto tempo pode levar a recuperação. Os backups devem ficar protegidos e em local separado. Também é importante testar a restauração e guardar os arquivos e configurações necessários.

## Modelos e distribuição

No particionamento, os dados são divididos; na replicação, são mantidas cópias em outros locais. No exercício, `cid % 2` separa os clientes entre IDs pares e ímpares. Para chegar ao total geral, é preciso somar os resultados das partições. Se uma delas falhar, o resultado será parcial.

Na réplica assíncrona, as alterações podem demorar para chegar à cópia. Assim, uma consulta feita logo após uma gravação pode mostrar dados antigos: no teste, o primário já mostrava `Cidade corrigida` enquanto a réplica ainda mostrava `Catalao`, e só depois da propagação a réplica foi atualizada ([`distribuido.txt`](resultados/distribuido.txt)). Quando é necessário ver a alteração imediatamente, a leitura deve ser feita no primário. Operações entre partições também precisam de coordenação.

O exemplo com ZODB mostra um banco orientado a objetos. Os objetos mantêm identidade e referências, e os dados continuam salvos após o `commit`. Esse exemplo é local, não distribuído. Na execução original do script, a identidade persistente mudou de uma execução para a outra (1 e depois 4), porque o teste `'cliente' not in raiz` procurava uma chave enquanto o objeto era gravado como atributo, e o cliente era recriado. Com a correção (`hasattr(raiz,'cliente')`), a identidade permaneceu 1 nas duas execuções ([`objetos_corrigido_1.txt`](resultados/objetos_corrigido_1.txt) e [`objetos_corrigido_2.txt`](resultados/objetos_corrigido_2.txt)).

O JSON permite armazenar documentos com campos variados. Grafos representam entidades como vértices e relações como arestas. O Redis trabalha com pares de chave e valor e permite definir expiração. Cada modelo atende a uma necessidade: o relacional facilita integridade e junções; objetos mantêm referências; documentos aceitam estruturas flexíveis; chave-valor permite buscas diretas; e grafos facilitam consultas de relacionamentos. O exercício foi feito no MySQL, não em bancos nativos desses modelos; a parte opcional do Redis não foi executada.

## Limitações e autoria

Os resultados devem ser conferidos com os testes feitos no ambiente. A simulação de distribuição usa arquivos locais, então não testa rede, failover ou transações distribuídas reais. Reiniciar o contêiner também não comprova recuperação de uma falha física. Os tempos medidos vêm de uma única execução. A parte opcional do Redis não foi executada, e o `08_motor.sql` não foi rodado durante a espera do cenário de bloqueio.

**Autoria:** Lucas Rander — desenvolvimento e execução das atividades do projeto.  
**Evidências:** as saídas reais dos testes estão em [`resultados/`](resultados/), organizadas em [`evidencias.md`](evidencias.md); concorrência em [`concorrencia.md`](concorrencia.md) e normalização em [`normalizacao.md`](normalizacao.md).  
Não incluir senhas, arquivos `.env` ou credenciais no repositório.
