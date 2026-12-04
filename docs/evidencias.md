# Evidências dos testes — Loja Cerrado

Este arquivo reúne, de forma organizada, as saídas **reais** dos testes executados para o trabalho NF3.
Os arquivos completos estão em [`resultados/`](resultados/); aqui ficam os trechos principais e o que cada um comprova.

**Ambiente:** GitHub Codespaces, Docker Compose, MySQL **8.4.13** (InnoDB, `REPEATABLE-READ` por padrão).
**Execução:** 03/12/2026 (os horários que aparecem dentro dos arquivos estão em UTC).
**Commit com as saídas dos testes:** `0796d38`.
**Autoria:** Lucas Rander. Nenhum arquivo contém senhas, `.env` ou credenciais (conferido com busca por `password`/`senha`).

## Índice

| # | Tema | Arquivo(s) | O que comprova |
|---|---|---|---|
| 1 | Ambiente | [inspecao.txt](resultados/inspecao.txt), [dependencias.txt](resultados/dependencias.txt) | Versão do MySQL, motor, isolamento, tabelas, chaves e CHECKs |
| 2 | Consultas | [consultas.txt](resultados/consultas.txt), [complementos.txt](resultados/complementos.txt), [ddl_dml.txt](resultados/ddl_dml.txt) | Seleção, JOINs, agregações, CTE, janela, `NOT IN` com `NULL` |
| 3 | SQL no Python | [python_normal.txt](resultados/python_normal.txt), [python_injecao.txt](resultados/python_injecao.txt) | Consulta parametrizada e tentativa de injeção |
| 4 | View, trigger e permissões | [views_triggers.txt](resultados/views_triggers.txt), [leitor_ok.txt](resultados/leitor_ok.txt), [leitor_negado.txt](resultados/leitor_negado.txt) | Auditoria por trigger, view sem CPF, conta restrita |
| 5 | Transações | [transacoes.txt](resultados/transacoes.txt), [reserva.txt](resultados/reserva.txt) | Reserva atômica |
| 6 | Concorrência | [concorrencia.md](concorrencia.md), [deadlock.txt](resultados/deadlock.txt) | Seis cenários em duas sessões |
| 7 | Índices e motor | [indices.txt](resultados/indices.txt), [motor.txt](resultados/motor.txt) | Plano de execução antes e depois do índice |
| 8 | Backup e restauração | [backup.txt](resultados/backup.txt), [restauracao.txt](resultados/restauracao.txt) | Checksum e conferência da base restaurada |
| 9 | Modelos e distribuição | [arquivos.txt](resultados/arquivos.txt), [distribuido.txt](resultados/distribuido.txt), [objetos_1.txt](resultados/objetos_1.txt), [objetos_2.txt](resultados/objetos_2.txt), [objetos_corrigido_1.txt](resultados/objetos_corrigido_1.txt), [objetos_corrigido_2.txt](resultados/objetos_corrigido_2.txt), [json_grafos.txt](resultados/json_grafos.txt) | Redundância, réplica assíncrona, objetos, JSON e grafo |
| 10 | Normalização | [normalizacao.txt](resultados/normalizacao.txt), [`sql/10_normalizacao.sql`](../sql/10_normalizacao.sql), [normalizacao.md](normalizacao.md) | 1FN, 2FN, 3FN, BCNF e PF/PJ |

## 1. Ambiente

```text
VERSION()	@@version_comment	@@default_storage_engine	@@transaction_isolation	@@autocommit
8.4.13	MySQL Community Server - GPL	InnoDB	REPEATABLE-READ	1
```

Contagem de registros da base original:

```text
tabela	n
CLIENTE	5
PEDIDO	5
PRODUTO	5
ITEM	9
CLIENTE_PF	4
CLIENTE_PJ	1
ENDERECO_ENTREGA	3
```

## 2. Consultas

Resultado completo das consultas básicas e de junção (`sql/03_consultas.sql`):

```text
cid	nome	cidade
1	Ana	Catalao
3	Carla	Catalao
5	Eva	Catalao
rid	descricao
10	Teclado
20	Mouse
40	Monitor
30	Cadeira
50	Mesa
pid	rid	qtd	preco
101	10	1	150.00
101	20	2	80.00
103	20	1	80.00
104	10	1	150.00
104	20	1	80.00
cid	nome
1	Ana
cid	nome	cidade
1	Ana	Catalao
3	Carla	Catalao
cid	nome	pid	status
1	Ana	101	CONCLUIDO
1	Ana	102	PENDENTE
2	Bruno	103	CONCLUIDO
3	Carla	104	CONCLUIDO
4	Diego	105	CANCELADO
cid	nome	pid
1	Ana	101
2	Bruno	103
3	Carla	104
4	Diego	NULL
5	Eva	NULL
cid	nome	pid
1	Ana	101
2	Bruno	103
3	Carla	104
4	Diego	NULL
5	Eva	NULL
cid	nome	pid
1	Ana	101
2	Bruno	103
3	Carla	104
pid	total
104	1130.00
103	980.00
cid	nome
5	Eva
rid	descricao
10	Teclado
20	Mouse
40	Monitor
linhas_itens	pedidos	faturamento
7	3	2420.00
pedidos	faturamento	ticket_medio
3	2420.00	806.67
```

Consultas complementares (CTE, função de janela, `CASE`, `COALESCE`, `UNION`; a última saída mostra o resultado `NULL` do `NOT IN` com `NULL`):

```text
pid	cid	total	posicao
104	3	1130.00	1
103	2	980.00	2
101	1	310.00	3
cid	nome	total_concluido
1	Ana	310.00
2	Bruno	980.00
3	Carla	1130.00
4	Diego	0.00
5	Eva	0.00
pid	situacao
101	Receita elegivel
102	Aguardar
103	Receita elegivel
104	Receita elegivel
105	Excluir
cidade
Catalao
Paracatu
Goiania
cidade
Catalao
Paracatu
Catalao
Catalao
Goiania
Catalao
resultado
NULL
```

Conferência com o relatório: pedidos concluídos acima de R$ 500 são o 104 (1130,00) e o 103 (980,00); os pedidos concluídos somam R$ 2.420,00, com ticket médio de R$ 806,67.

## 3. SQL no Python (parâmetros e injeção)

Cidade normal (`--cidade Catalao`):

```text
{'cid': 1, 'nome': 'Ana', 'cidade': 'Catalao'}
{'cid': 3, 'nome': 'Carla', 'cidade': 'Catalao'}
{'cid': 5, 'nome': 'Eva', 'cidade': 'Catalao'}
```

Tentativa de injeção (`--cidade "' OR 1=1 -- "`):

```text
(sem saída: o comando não imprimiu nenhuma linha)
```

O texto `' OR 1=1 -- ` foi tratado como valor da cidade e não como SQL, então nenhuma linha foi devolvida (se tivesse sido interpretado como SQL, todos os clientes apareceriam).

## 4. View, trigger e permissões

Trigger `AFTER UPDATE` registrando `OLD`/`NEW` na auditoria, e a view `V_VENDAS_CONCLUIDAS` (sem CPF nem endereço):

```text
id	rid	antes	depois	conta	instante
1	10	10	11	root@localhost	2026-12-03 19:25:56.774823
pid	cid	total
101	1	310.00
103	2	980.00
104	3	1130.00
```

Conta restrita `leitor_nf3`: lê produtos e a view (`leitor_ok.txt`)...

```text
rid	descricao	categoria
10	Teclado	Informatica
20	Mouse	Informatica
30	Cadeira	Moveis
40	Monitor	Informatica
50	Mesa	Moveis
pid	cid	total
101	1	310.00
103	2	980.00
104	3	1130.00
```

...mas é **negada** ao consultar o CPF (`leitor_negado.txt`):

```text
ERROR 1142 (42000) at line 1: SELECT command denied to user 'leitor_nf3'@'localhost' for table 'CLIENTE_PF'
```

## 5. Transações e reserva

```text
linhas_alteradas
1
rid	saldo
10	9
20	20
id	rid	qtd	criada_em
1	10	1	2026-12-03 19:26:17.756989
```

```text
{'reserva': 2, 'status': 'confirmada'}
```

## 6. Concorrência

Os seis cenários foram executados manualmente em duas sessões (A e B). Comandos, valores observados e conclusões estão em [concorrencia.md](concorrencia.md). Trecho do relatório de deadlock do InnoDB (`SHOW ENGINE INNODB STATUS`), arquivo completo em [deadlock.txt](resultados/deadlock.txt):

```text
LATEST DETECTED DEADLOCK
2026-12-04 00:06:49 127447396877888
*** (1) TRANSACTION:
TRANSACTION 2392, ACTIVE 14 sec starting index read
MySQL thread id 286, OS thread handle 127447256229440, query id 1464 localhost root updating
UPDATE ESTOQUE SET saldo=saldo+1 WHERE rid=20
*** (1) HOLDS THE LOCK(S):
RECORD LOCKS space id 9 page no 4 n bits 80 index PRIMARY of table `nf3_lab`.`ESTOQUE` trx id 2392 lock_mode X locks rec but not gap
 3: len 7; hex 5465636c61646f; asc Teclado;;
*** (1) WAITING FOR THIS LOCK TO BE GRANTED:
RECORD LOCKS space id 9 page no 4 n bits 80 index PRIMARY of table `nf3_lab`.`ESTOQUE` trx id 2392 lock_mode X locks rec but not gap waiting
 3: len 5; hex 4d6f757365; asc Mouse;;
*** (2) TRANSACTION:
TRANSACTION 2393, ACTIVE 10 sec starting index read
MySQL thread id 288, OS thread handle 127447255172672, query id 1473 localhost root updating
UPDATE ESTOQUE SET saldo=saldo+1 WHERE rid=10
*** (2) HOLDS THE LOCK(S):
RECORD LOCKS space id 9 page no 4 n bits 80 index PRIMARY of table `nf3_lab`.`ESTOQUE` trx id 2393 lock_mode X locks rec but not gap
 3: len 5; hex 4d6f757365; asc Mouse;;
*** (2) WAITING FOR THIS LOCK TO BE GRANTED:
RECORD LOCKS space id 9 page no 4 n bits 80 index PRIMARY of table `nf3_lab`.`ESTOQUE` trx id 2393 lock_mode X locks rec but not gap waiting
 3: len 7; hex 5465636c61646f; asc Teclado;;
*** WE ROLL BACK TRANSACTION (2)
```

## 7. Índices e motor

Plano de execução da consulta por `cid=42` e `status='CONCLUIDO'` em `PEDIDO_MASSA` (100.000 linhas), antes e depois do índice composto `(cid,status,criado_em,id)`. As quebras de linha do `EXPLAIN` foram reformatadas para leitura; o arquivo original é [indices.txt](resultados/indices.txt).

```text
-> Sort: PEDIDO_MASSA.criado_em, PEDIDO_MASSA.id  (cost=12858 rows=118239) (actual time=23.3..23.3 rows=33 loops=1)
    -> Filter: ((PEDIDO_MASSA.cid = 42) and (PEDIDO_MASSA.`status` = 'CONCLUIDO'))  (cost=12858 rows=118239) (actual time=0.416..23.1 rows=33 loops=1)
        -> Table scan on PEDIDO_MASSA  (cost=12858 rows=118239) (actual time=0.303..18.3 rows=100000 loops=1)

-> Covering index lookup on PEDIDO_MASSA using ix_cliente_status_data (cid=42, status='CONCLUIDO')  (cost=4.55 rows=33) (actual time=0.0187..0.0235 rows=33 loops=1)
```

Antes: varredura da tabela (100.000 linhas lidas, ~23,3 ms). Depois: busca pelo índice (33 linhas, ~0,02 ms) e sem etapa de ordenação. É uma única execução neste ambiente, por isso não é apresentado um percentual de ganho como valor geral. O arquivo [motor.txt](resultados/motor.txt) traz parâmetros do InnoDB e o `SHOW ENGINE INNODB STATUS` num momento sem transações em espera.

## 8. Backup e restauração

```text
Backup: backups/loja_20261203T192617Z.sql
```

```text
backups/loja_20261203T192617Z.sql: OK
clientes
5
itens
9
total
4220.00
Base restaurada: loja_restore_20261203192618_22700; tempo SQL: 1s
```

O checksum conferiu (`OK`) e a base restaurada, criada ao lado da original, tem 5 clientes, 9 itens e total de R$ 4.220,00.

## 9. Modelos e distribuição

Arquivo redundante (a mesma pessoa com cidades diferentes em linhas diferentes):

```text
{'pid': 101, 'cid': 1, 'nome': 'Ana', 'cidade': 'Paracatu', 'rid': 10}
{'pid': 101, 'cid': 1, 'nome': 'Ana', 'cidade': 'Catalao', 'rid': 20}
```

Réplica assíncrona simulada: antes da propagação a réplica ainda mostra a cidade antiga:

```text
Primario: {'cid': 1, 'nome': 'Ana', 'cidade': 'Cidade corrigida'}
Replica antes da propagacao: {'cid': 1, 'nome': 'Ana', 'cidade': 'Catalao'}
Pressione ENTER para propagar a escrita para a replica...Replica depois: {'cid': 1, 'nome': 'Ana', 'cidade': 'Cidade corrigida'}
Global ordenado: [{'cid': 1, 'nome': 'Ana', 'cidade': 'Cidade corrigida'}, {'cid': 2, 'nome': 'Bruno', 'cidade': 'Paracatu'}, {'cid': 3, 'nome': 'Carla', 'cidade': 'Catalao'}, {'cid': 4, 'nome': 'Diego', 'cidade': 'Goiania'}, {'cid': 5, 'nome': 'Eva', 'cidade': 'Catalao'}]
```

Banco de objetos (ZODB), execução **original** do script (a identidade mudou de uma execução para a outra):

```text
Classe: ClientePJ
Identidade persistente: 0000000000000001
Referencia compartilhada: True
Abort restaurou nome: True
```

```text
Classe: ClientePJ
Identidade persistente: 0000000000000004
Referencia compartilhada: True
Abort restaurou nome: True
```

Execução **corrigida** (a identidade persistente se mantém entre execuções):

```text
Classe: ClientePJ
Identidade persistente: 0000000000000001
Referencia compartilhada: True
Abort restaurou nome: True
```

```text
Classe: ClientePJ
Identidade persistente: 0000000000000001
Referencia compartilhada: True
Abort restaurou nome: True
```

JSON e grafo (consulta recursiva):

```text
id	nome
1	Ana
dados
{"cid": 1, "nome": "Ana", "cidade": "Catalao", "preferencias": ["Informatica", "Moveis"]}
origem	destino	profundidade
1	2	1
1	4	1
1	3	2
1	5	2
```

## 10. Normalização

Script [`sql/10_normalizacao.sql`](../sql/10_normalizacao.sql) e saída completa em [normalizacao.txt](resultados/normalizacao.txt). A análise de cada caso está em [normalizacao.md](normalizacao.md).

## 11. Observações e limitações

- **Primeira execução dos testes em Python e de objetos:** falharam por falta de dependências (`pymysql`, `transaction`), porque a instalação (`pip install`) foi interrompida. Depois de recriar o ambiente virtual e instalar `requirements.txt`, os testes foram refeitos e os arquivos atuais são os da segunda execução.
- **Script de objetos:** o teste `'cliente' not in raiz` procurava uma chave, mas o objeto era gravado como atributo; por isso o cliente era recriado a cada execução (identidades 1 e 4). A correção `hasattr(raiz,'cliente')` foi aplicada em `labs/objetos.py`.
- **Concorrência:** duas tentativas não valeram e foram repetidas depois de um novo reset do estoque (detalhes em [concorrencia.md](concorrencia.md)).
- **Não executado:** a parte opcional do Redis; e o `sql/08_motor.sql` não foi rodado em um terceiro terminal enquanto a sessão B esperava no cenário 5 (foi executado separadamente).
- **Distribuição simulada:** usa arquivos locais; não testa rede, failover ou transações distribuídas reais. Reiniciar o contêiner não comprova recuperação de falha física.
- Os tempos medidos são de uma única execução e variam com o ambiente.
