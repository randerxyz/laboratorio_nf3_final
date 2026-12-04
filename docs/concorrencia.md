> Resultados obtidos nos testes: veja a seção **Resultados obtidos** ao final deste arquivo.

# Concorrência: execução manual em duas sessões

Abra dois terminais do Codespace. Em CADA um:

```bash
bash scripts/mysql.sh --interativo nf3_lab
```

Identifique como A e B. Não cole a tabela inteira de uma vez: execute **uma linha por etapa** na sessão indicada. `START TRANSACTION` e os demais comandos precisam ocorrer na mesma conexão. O script não automatiza a ordem nem os tempos.

Antes de cada cenário: `ROLLBACK;` nas duas sessões; em A, execute `SET autocommit=1; UPDATE ESTOQUE SET saldo=10 WHERE rid IN (10,20);`. Isso altera apenas o estoque didático. Não reinicie saldos enquanto houver transações abertas.

## 1. Leitura suja — Q07

| Passo | Sessão A | Sessão B |
|---|---|---|
| 1 | `START TRANSACTION;` | |
| 2 | `UPDATE ESTOQUE SET saldo=99 WHERE rid=10;` | |
| 3 | | `SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED;` |
| 4 | | `START TRANSACTION; SELECT saldo FROM ESTOQUE WHERE rid=10;` |
| 5 | `ROLLBACK;` | |
| 6 | | `SELECT saldo FROM ESTOQUE WHERE rid=10; COMMIT;` |

B pode ver 99 antes de A confirmar e 10 após rollback. Repita com READ COMMITTED: B deve ler 10 mesmo enquanto A mantém a alteração não confirmada. Não use SELECT FOR UPDATE neste cenário: é outro tipo de leitura.

## 2. Leitura não repetível

| Passo | Sessão A | Sessão B |
|---|---|---|
| 1 | `SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED; START TRANSACTION; SELECT saldo FROM ESTOQUE WHERE rid=10;` | |
| 2 | | `START TRANSACTION; UPDATE ESTOQUE SET saldo=15 WHERE rid=10; COMMIT;` |
| 3 | `SELECT saldo FROM ESTOQUE WHERE rid=10; COMMIT;` | |

A lê 10 e depois 15. Repita a preparação e use REPEATABLE READ em A: SELECTs consistentes comuns usam o snapshot estabelecido pela primeira leitura. Não generalize esse resultado a leituras bloqueantes/UPDATE, que têm semântica diferente.

## 3. Fantasma

Remova eventual linha do experimento anterior: `DELETE FROM ESTOQUE WHERE rid=99;` com autocommit, sem transações abertas.

| Passo | Sessão A | Sessão B |
|---|---|---|
| 1 | `SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED; START TRANSACTION; SELECT rid FROM ESTOQUE WHERE preco>500 ORDER BY rid;` | |
| 2 | | `INSERT INTO ESTOQUE VALUES(99,'Extra',700,1); COMMIT;` |
| 3 | `SELECT rid FROM ESTOQUE WHERE preco>500 ORDER BY rid; COMMIT;` | |

Surge uma linha no conjunto. Repita com REPEATABLE READ em A depois de remover 99: SELECT consistente comum mantém o snapshot. Em leituras de intervalo com FOR UPDATE, índices e next-key locks podem bloquear inserções; é um experimento adicional, não o mesmo mecanismo do snapshot.

## 4. Atualização perdida por cálculo obsoleto na aplicação

Reinicie saldo de rid=10 em 10. Use READ COMMITTED e autocommit=1 em ambas.

| Passo | Sessão A | Sessão B |
|---|---|---|
| 1 | `SELECT saldo FROM ESTOQUE WHERE rid=10;` | |
| 2 | | `SELECT saldo FROM ESTOQUE WHERE rid=10;` |
| 3 | `UPDATE ESTOQUE SET saldo=9 WHERE rid=10;` | |
| 4 | | `UPDATE ESTOQUE SET saldo=9 WHERE rid=10;` |

Duas vendas calculadas sobre saldo 10 resultam em 9, não 8. O problema é gravar um valor calculado com leitura antiga. Compare com duas execuções de `UPDATE ESTOQUE SET saldo=saldo-1 WHERE rid=10 AND saldo>=1; SELECT ROW_COUNT();`: o cálculo é feito pelo banco com controle de concorrência.

## 5. Bloqueio pessimista e leitura atual

| Passo | Sessão A | Sessão B |
|---|---|---|
| 1 | `START TRANSACTION; SELECT saldo FROM ESTOQUE WHERE rid=10 FOR UPDATE;` | |
| 2 | | `SET SESSION innodb_lock_wait_timeout=20; START TRANSACTION; UPDATE ESTOQUE SET saldo=saldo-1 WHERE rid=10 AND saldo>=1;` |
| 3 | `UPDATE ESTOQUE SET saldo=saldo-1 WHERE rid=10 AND saldo>=1; COMMIT;` | aguardando |
| 4 | | comando retorna; `SELECT ROW_COUNT(); COMMIT;` |

Execute o passo 3 antes de 20 segundos para observar liberação normal. Se houver timeout, faça ROLLBACK em B e repita: timeout de statement não implica sempre rollback da transação inteira.

Em um terceiro terminal, enquanto B espera: `bash scripts/mysql.sh < sql/08_motor.sql`. Procure o lock e a espera no performance_schema.

## 6. Deadlock com ordem inversa

| Passo | Sessão A | Sessão B |
|---|---|---|
| 1 | `START TRANSACTION; UPDATE ESTOQUE SET saldo=saldo+1 WHERE rid=10;` | |
| 2 | | `START TRANSACTION; UPDATE ESTOQUE SET saldo=saldo+1 WHERE rid=20;` |
| 3 | `UPDATE ESTOQUE SET saldo=saldo+1 WHERE rid=20;` (aguarda) | |
| 4 | | `UPDATE ESTOQUE SET saldo=saldo+1 WHERE rid=10;` |
| 5 | confirme ou desfaça a sobrevivente | uma sessão recebe erro de deadlock |

Não presuma qual será a vítima. Registre o erro, encerre ambas com ROLLBACK e consulte SHOW ENGINE INNODB STATUS. Corrija adquirindo locks na mesma ordem (rid crescente), reduzindo duração e prevendo retry limitado da transação inteira.

## 7. Starvation e MVCC

Starvation é adiamento repetido de uma transação; não precisa existir ciclo de espera. Faça uma linha do tempo hipotética e proponha métricas/limites de espera. Este roteiro não promete reproduzi-la deterministicamente no escalonador do InnoDB.

Explique MVCC com versões e visibilidade de snapshots: leitura consistente pode usar versões anteriores sem esperar por um escritor; isso não significa que todo SELECT seja livre de bloqueios ou que todo isolamento seja serializável.

Ao finalizar cada experiência: COMMIT ou ROLLBACK, depois `exit`. Nunca deixe terminal com transação aberta durante o intervalo.

---

# Resultados obtidos

Execução manual em duas sessões do MySQL 8.4.13 (`bash scripts/mysql.sh --interativo nf3_lab`), em 03/12/2026, no GitHub Codespaces. A = primeira sessão, B = segunda. Antes de cada cenário foi feito `ROLLBACK;` nas duas e o estoque foi reiniciado conforme o roteiro (`UPDATE ESTOQUE SET saldo=10 WHERE rid IN (10,20);`).

| # | Cenário | Nível | Observado | Conclusão |
|---|---|---|---|---|
| 1 | Leitura suja | READ UNCOMMITTED | B leu **99** com A ainda sem confirmar; depois do `ROLLBACK` de A, B leu **10** | B viu um valor que nunca foi confirmado |
| 1 | Leitura suja | READ COMMITTED | B leu **10** enquanto A mantinha a alteração não confirmada | Não há leitura suja |
| 2 | Não repetível | READ COMMITTED | A leu **10** e, depois de B confirmar, leu **15** | Duas leituras iguais na mesma transação deram valores diferentes |
| 2 | Não repetível | REPEATABLE READ | A leu **10** nas duas leituras; só depois do `COMMIT` de A o valor apareceu como **15** | A leitura consistente manteve o snapshot |
| 3 | Fantasma | READ COMMITTED | A viu **30, 40** e depois **30, 40, 99** | Surgiu uma linha nova no mesmo filtro |
| 3 | Fantasma | REPEATABLE READ | A viu **30, 40** nas duas consultas, mesmo com B inserindo e confirmando o 99 | O snapshot escondeu a nova linha |
| 4 | Atualização perdida | READ COMMITTED | A e B leram **10**; A gravou 9 (`Changed: 1`), B gravou 9 (`Changed: 0`); saldo final **9** | Duas vendas deveriam deixar 8: uma foi perdida |
| 4 | Comparação | READ COMMITTED | Com `saldo=saldo-1 ... AND saldo>=1`: A e B tiveram `Changed: 1` e `ROW_COUNT()=1`; saldo final **8** | O cálculo feito pelo banco preserva as duas vendas |
| 5 | Bloqueio | InnoDB (`FOR UPDATE`) | O `UPDATE` de B ficou esperando e só retornou após o `COMMIT` de A (**5,03 s**); depois `Changed: 1`, `ROW_COUNT()=1`, saldo final **8** | B aguardou o bloqueio exclusivo de A |
| 6 | Deadlock | InnoDB | B recebeu `ERROR 1213 (40001): Deadlock found when trying to get lock; try restarting transaction` | O InnoDB detectou o ciclo e cancelou B |

## Detalhes por cenário

### 1. Leitura suja

Em A: `START TRANSACTION; UPDATE ESTOQUE SET saldo=99 WHERE rid=10;` e depois `ROLLBACK;`.
Em B: `SET SESSION TRANSACTION ISOLATION LEVEL READ UNCOMMITTED; START TRANSACTION; SELECT saldo FROM ESTOQUE WHERE rid=10;` retornou 99; após o `ROLLBACK` de A, `SELECT saldo FROM ESTOQUE WHERE rid=10; COMMIT;` retornou 10.
Repetido com `READ COMMITTED` em B: a primeira leitura já retornou 10.

### 2. Leitura não repetível

Em A: `SET SESSION TRANSACTION ISOLATION LEVEL READ COMMITTED; START TRANSACTION; SELECT saldo FROM ESTOQUE WHERE rid=10;` retornou 10.
Em B: `START TRANSACTION; UPDATE ESTOQUE SET saldo=15 WHERE rid=10; COMMIT;` (`Changed: 1`).
Em A: `SELECT saldo FROM ESTOQUE WHERE rid=10; COMMIT;` retornou 15.
Com `REPEATABLE READ` em A, a segunda leitura retornou 10 e, depois do `COMMIT`, uma nova consulta retornou 15 (o valor que B confirmou).

### 3. Fantasma

Antes: `DELETE FROM ESTOQUE WHERE rid=99;`. Em A: `SELECT rid FROM ESTOQUE WHERE preco>500 ORDER BY rid;` retornou 30 e 40. Em B: `INSERT INTO ESTOQUE VALUES(99,'Extra',700,1); COMMIT;`. Com `READ COMMITTED`, a segunda consulta de A retornou 30, 40 e 99; com `REPEATABLE READ` (depois de remover o 99 e repetir), retornou apenas 30 e 40.

### 4. Atualização perdida

Passos executados uma vez cada: A e B leem 10; A `UPDATE ESTOQUE SET saldo=9 WHERE rid=10;` (`Changed: 1`); B `UPDATE ESTOQUE SET saldo=9 WHERE rid=10;` (`Changed: 0`); leitura final: 9.
Comparação (depois de restaurar o saldo para 10): em cada sessão, `UPDATE ESTOQUE SET saldo=saldo-1 WHERE rid=10 AND saldo>=1; SELECT ROW_COUNT();` retornou `Changed: 1` e `ROW_COUNT() = 1`; leitura final: 8.

### 5. Bloqueio pessimista

A: `START TRANSACTION; SELECT saldo FROM ESTOQUE WHERE rid=10 FOR UPDATE;` (saldo 10).
B: `SET SESSION innodb_lock_wait_timeout=20; START TRANSACTION; UPDATE ESTOQUE SET saldo=saldo-1 WHERE rid=10 AND saldo>=1;` ficou esperando.
A: `UPDATE ESTOQUE SET saldo=saldo-1 WHERE rid=10 AND saldo>=1; COMMIT;`
B concluiu o `UPDATE` em 5,03 s (`Changed: 1`), com `ROW_COUNT() = 1`; leitura final em A: 8. Não houve timeout.

### 6. Deadlock com ordem inversa

A: `START TRANSACTION; UPDATE ESTOQUE SET saldo=saldo+1 WHERE rid=10;`
B: `START TRANSACTION; UPDATE ESTOQUE SET saldo=saldo+1 WHERE rid=20;`
A: `UPDATE ESTOQUE SET saldo=saldo+1 WHERE rid=20;` (aguardou)
B: `UPDATE ESTOQUE SET saldo=saldo+1 WHERE rid=10;` → `ERROR 1213 (40001): Deadlock found when trying to get lock; try restarting transaction`.
Depois: `ROLLBACK;` nas duas sessões. Trecho do `SHOW ENGINE INNODB STATUS` (arquivo completo em [`resultados/deadlock.txt`](resultados/deadlock.txt)):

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

O relatório mostra a transação 2392 (A, thread 286) segurando o registro do `rid=10` (linha `Teclado`) e esperando o `rid=20` (linha `Mouse`), e a transação 2393 (B, thread 288) segurando o `rid=20` e esperando o `rid=10`. O InnoDB escolheu a transação 2 (B) como vítima, o que bate com o erro 1213 recebido em B. A vítima não era previsível; neste teste foi B.

**Correção:** adquirir os bloqueios sempre na mesma ordem (por exemplo, `rid` crescente), manter as transações curtas e prever novas tentativas limitadas da transação inteira quando o erro 1213 ocorrer.

### 7. Starvation e MVCC (explicação, não é experimento)

**Starvation (linha do tempo hipotética).** Uma transação T1 pede o bloqueio exclusivo da linha `rid=10`. Enquanto T1 espera, transações curtas T2, T3, T4... chegam e conseguem o bloqueio antes dela, repetidas vezes. T1 estoura o `innodb_lock_wait_timeout`, é repetida e volta ao fim da espera. Não há ciclo de espera (diferente do deadlock): T1 é apenas adiada de novo e de novo. Este roteiro não reproduz isso de forma determinística, então o texto é uma hipótese.
**Métricas e limites propostos:** tempo máximo de espera por bloqueio (p95/p99); número de novas tentativas por transação, com limite (por exemplo, 3, com espera crescente); quantidade de erros `Lock wait timeout exceeded`; idade da transação mais antiga em espera (consultando `performance_schema.data_lock_waits` e `information_schema.INNODB_TRX`); alerta quando a espera passar de um limite (por exemplo, 10 s); transações curtas e acesso aos registros sempre na mesma ordem.

**MVCC.** O InnoDB guarda versões anteriores das linhas (no undo log). No `REPEATABLE READ`, o primeiro `SELECT` consistente cria um *snapshot*: alterações confirmadas depois dele não são visíveis e a versão antiga é usada, sem esperar o escritor. Foi isso que se viu nos cenários 2 e 3 (A leu 10 e não viu o 99). No `READ COMMITTED`, cada consulta cria um snapshot novo, por isso A viu o 15 e o 99. Isso não significa que todo `SELECT` seja livre de bloqueios: leituras com `FOR UPDATE` e `UPDATE` usam a versão atual e esperam (cenário 5), e `REPEATABLE READ` não é o mesmo que serializável.

## Observações sobre a execução

- Duas tentativas **não valeram** e foram repetidas: a primeira tentativa do cenário 2 com `REPEATABLE READ` começou com o saldo já em 15 (o reset não tinha sido executado), e a primeira tentativa do cenário 4 teve um comando colado em duplicidade (`ERROR 1064`), então só a sessão B alterou o saldo. Os valores da tabela acima são das execuções válidas, feitas depois de um novo reset.
- No cenário 5, a parte opcional do roteiro (rodar `sql/08_motor.sql` em um terceiro terminal enquanto B espera) não foi feita; o `08_motor.sql` foi executado em outro momento (`resultados/motor.txt`).
