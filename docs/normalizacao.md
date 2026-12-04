# Oficina de modelagem e normalização

## Dependências da Loja Cerrado

Sob as regras dadas: cid → nome,cidade; pid → cid,status; rid → descricao,categoria;
(pid,rid) → qtd,preco; (cid,seq) → logradouro.
Não suponha nome → cid, cidade → nome ou rid → preco histórico.
O mesmo produto pode ser vendido por preços diferentes em pedidos diferentes.

1. Desenhe CLIENTE 1:N PEDIDO, PEDIDO N:N PRODUTO via ITEM e CLIENTE 1:N ENDERECO_ENTREGA.
2. Diferencie participação mínima e máxima: um cliente pode ter zero pedidos; cada pedido tem exatamente um cliente.
3. ITEM é associativa. ENDERECO_ENTREGA tem chave parcial seq e identificação dependente de cid.
4. PEDIDO continua entidade forte: possuir FK não o torna automaticamente entidade fraca.
5. CLIENTE_PF/PJ: as FKs não garantem totalidade/disjunção. Demonstre em transação e desfaça.
6. A Q08 da prova usa especialização SOBREPOSTA; a regra pretendida PF/PJ deste laboratório é DISJUNTA. A estrutura PK/FK permite ambas; a regra de negócio precisa ser aplicada.

## 1FN: atributos com múltiplos valores

VENDA_BRUTA(pid,cid,nome,cidade,produtos='10,20',quantidades='1,2').
Explique por que listas em campos dificultam integridade e consultas. Transforme em linhas de itens com valores atômicos para o domínio do exercício; apenas separar listas não resolve todas as dependências.

## 2FN: dependência parcial

MATRICULA(matricula_aluno,codigo_curso,nome_aluno,nome_curso,situacao).
Chave: (matricula_aluno,codigo_curso).
matricula_aluno → nome_aluno; codigo_curso → nome_curso;
(matricula_aluno,codigo_curso) → situacao.
Escreva DDL de ALUNO, CURSO e MATRICULA em nf3_lab; carregue dois alunos em dois cursos.
Preserve situacao na associação. Demonstre junção sem perda e manutenção de nomes sem repetição.

## 3FN: dependência transitiva

PEDIDO_REDUNDANTE(pid,cid,nome,cidade,status).
pid → cid,status; cid → nome,cidade.
Mesmo com PK simples, os dados de cliente devem ser separados: explique a dependência transitiva e as anomalias de atualização, inserção e exclusão.

## BCNF: caso que a 3FN não resolve

ALOCACAO(aluno,disciplina,professor).
Regras: (aluno,disciplina) → professor; professor → disciplina.
Um professor leciona somente uma disciplina; uma disciplina pode ter vários professores.
Chaves candidatas: (aluno,disciplina) e (aluno,professor).
Todos os atributos são primos, portanto a relação satisfaz 3FN para essas dependências.
professor não é superchave: professor → disciplina viola BCNF.

Tarefa: decomponha em PROFESSOR_DISCIPLINA(professor,disciplina) e ALUNO_PROFESSOR(aluno,professor).
A interseção professor determina a primeira relação: decomposição sem perda para instâncias válidas.
Mas (aluno,disciplina) → professor NÃO é preservada apenas pelas restrições locais:
se dois professores da mesma disciplina forem associados ao mesmo aluno, será necessária validação adicional.
Mostre esse contraexemplo com SQL. Não declare que toda decomposição BCNF preserva dependências.

## Critério de entrega

Para cada caso apresente chaves candidatas, dependências, forma normal violada, DDL proposto e consultas de reconstrução. Forma normal depende das dependências funcionais assumidas, não apenas de quantas tabelas foram criadas.

---

# Resolução

Todo o SQL abaixo está em [`../sql/10_normalizacao.sql`](../sql/10_normalizacao.sql) e a saída completa da execução (MySQL 8.4.13, 03/12/2026) está em [`resultados/normalizacao.txt`](resultados/normalizacao.txt). As tabelas criadas usam o prefixo `EX_` no banco `nf3_lab`.

## Dependências da Loja Cerrado

1. **Modelo:** CLIENTE 1:N PEDIDO; PEDIDO N:N PRODUTO por meio de ITEM (associativa, com `qtd` e `preco`); CLIENTE 1:N ENDERECO_ENTREGA.
2. **Participação:** um cliente pode ter zero pedidos (mínimo 0, máximo N); cada pedido tem exatamente um cliente (mínimo 1, máximo 1, garantido por `cid NOT NULL` e a chave estrangeira).
3. **ITEM** é associativa, com chave `(pid,rid)`. **ENDERECO_ENTREGA** tem chave parcial `seq` e a chave `(cid,seq)`: sua identificação depende de `cid`, por isso é entidade fraca.
4. **PEDIDO é entidade forte:** tem chave própria (`pid`). Possuir a FK `cid` não o torna fraco.
5. **CLIENTE_PF / CLIENTE_PJ:** as chaves estrangeiras garantem que o cliente exista, mas não garantem totalidade nem disjunção. Demonstrado em transação e desfeito com `ROLLBACK` (final de `normalizacao.txt`):
   - disjunção violada: o cliente 5 (Eva), que já era PJ, foi inserido também como PF e ficou com `e_pf=1` e `e_pj=1`;
   - totalidade violada: o cliente 6 (Fabio) foi inserido em CLIENTE sem existir em PF nem em PJ (`e_pf=0`, `e_pj=0`);
   - depois do `ROLLBACK`, os dados voltaram a 5 clientes, 4 PF e 1 PJ.

   Para impor a regra seria preciso validação adicional (por exemplo, triggers ou validação na aplicação; uma alternativa de modelagem é uma coluna de tipo no supertipo com FK composta, o que resolve a disjunção, mas a totalidade ainda exige validação). Isso é uma proposta e não foi testado aqui.
6. **Q08 (sobreposta) × regra do laboratório (disjunta):** a estrutura PK/FK permite as duas; qual vale é regra de negócio que precisa ser aplicada.

## 1FN: atributos com múltiplos valores

**Relação:** `VENDA_BRUTA(pid,cid,nome,cidade,produtos,quantidades)` com `produtos='10,20'` e `quantidades='1,2'`.
**Chave candidata:** `pid`. **Dependências:** `pid → cid`; `cid → nome,cidade`; cada item/quantidade depende do pedido e do produto.
**Forma normal violada:** 1FN, porque `produtos` e `quantidades` guardam listas.
**Por que é um problema:** não há chave estrangeira para o produto, não dá para aplicar `CHECK (qtd>0)` por item, o pareamento por posição entre as duas listas é frágil e as buscas são pouco confiáveis. Na execução, a busca `produtos LIKE '%2%'` devolveu o pedido 101 mesmo sem existir o produto 2.

**DDL proposto:**

```sql
CREATE TABLE EX_VENDA_ITEM_1FN (
  pid INT NOT NULL, cid INT NOT NULL, nome VARCHAR(100) NOT NULL, cidade VARCHAR(100) NOT NULL,
  rid INT NOT NULL, qtd INT NOT NULL CHECK (qtd>0),
  PRIMARY KEY (pid,rid)
) ENGINE=InnoDB;
```

**Consulta de reconstrução e busca:**

```sql
SELECT * FROM EX_VENDA_ITEM_1FN ORDER BY rid;
SELECT pid FROM EX_VENDA_ITEM_1FN WHERE rid=2;   -- nenhuma linha
SELECT pid,qtd FROM EX_VENDA_ITEM_1FN WHERE rid=20;
```

**Resultado:** duas linhas (produtos 10 e 20), a busca pelo produto 2 não devolveu nada e a do produto 20 devolveu `pid=101, qtd=2`.
**Limite desta etapa:** separar as listas resolve a 1FN, mas `pid → cid,nome,cidade` depende só de parte da chave `(pid,rid)` e `nome`/`cidade` se repetem (`linhas_repetidas = 2`). Isso leva à 2FN e à 3FN.

## 2FN: dependência parcial

**Relação:** `MATRICULA(matricula_aluno,codigo_curso,nome_aluno,nome_curso,situacao)`.
**Chave candidata:** `(matricula_aluno,codigo_curso)`.
**Dependências:** `matricula_aluno → nome_aluno`; `codigo_curso → nome_curso`; `(matricula_aluno,codigo_curso) → situacao`.
**Forma normal violada:** 2FN, porque `nome_aluno` e `nome_curso` dependem de apenas parte da chave.

**DDL proposto:**

```sql
CREATE TABLE EX_ALUNO (
  matricula_aluno INT PRIMARY KEY, nome_aluno VARCHAR(100) NOT NULL
) ENGINE=InnoDB;
```

```sql
CREATE TABLE EX_CURSO (
  codigo_curso VARCHAR(10) PRIMARY KEY, nome_curso VARCHAR(100) NOT NULL
) ENGINE=InnoDB;
```

```sql
CREATE TABLE EX_MATRICULA (
  matricula_aluno INT NOT NULL, codigo_curso VARCHAR(10) NOT NULL, situacao VARCHAR(20) NOT NULL,
  PRIMARY KEY (matricula_aluno,codigo_curso),
  CONSTRAINT fk_exmat_aluno FOREIGN KEY (matricula_aluno) REFERENCES EX_ALUNO(matricula_aluno),
  CONSTRAINT fk_exmat_curso FOREIGN KEY (codigo_curso) REFERENCES EX_CURSO(codigo_curso)
) ENGINE=InnoDB;
```

**Carga:** dois alunos (2024001 Marina e 2024002 Paulo) em dois cursos (BD e RED), 4 matrículas; `situacao` fica na associação.

**Junção sem perda (reconstrói a relação original):**

```sql
SELECT m.matricula_aluno,a.nome_aluno,m.codigo_curso,c.nome_curso,m.situacao
FROM EX_MATRICULA m
JOIN EX_ALUNO a ON a.matricula_aluno=m.matricula_aluno
JOIN EX_CURSO c ON c.codigo_curso=m.codigo_curso
ORDER BY m.matricula_aluno,m.codigo_curso;
```

**Resultado:** 4 linhas, iguais às da relação original. **Manutenção sem repetição:** um único `UPDATE EX_CURSO SET nome_curso='Banco de Dados Relacional' WHERE codigo_curso='BD';` mudou o nome do curso para os dois alunos matriculados nele.

## 3FN: dependência transitiva

**Relação:** `PEDIDO_REDUNDANTE(pid,cid,nome,cidade,status)`.
**Chave candidata:** `pid`. **Dependências:** `pid → cid,status`; `cid → nome,cidade`.
**Forma normal violada:** 3FN: `pid → cid → nome,cidade` é uma dependência transitiva, pois `cid` não é superchave. Ter chave simples não evita isso.

**Anomalias observadas:**
- *Atualização:* mudar a cidade em uma linha (pedido 101) deixou o cliente 1 com duas cidades diferentes (`cidades_distintas = 2`).
- *Exclusão:* apagar o único pedido do cliente 2 (pedido 103) apagou também os dados do cliente (`linhas_do_cliente_2 = 0`).
- *Inserção:* não há como cadastrar um cliente sem pedido, porque `pid` é a chave.

**DDL proposto:**

```sql
CREATE TABLE EX_CLIENTE3 (
  cid INT PRIMARY KEY, nome VARCHAR(100) NOT NULL, cidade VARCHAR(100) NOT NULL
) ENGINE=InnoDB;
```

```sql
CREATE TABLE EX_PEDIDO3 (
  pid INT PRIMARY KEY, cid INT NOT NULL, status VARCHAR(12) NOT NULL,
  CONSTRAINT fk_expedido3_cliente FOREIGN KEY (cid) REFERENCES EX_CLIENTE3(cid)
) ENGINE=InnoDB;
```

**Reconstrução:**

```sql
SELECT p.pid,c.cid,c.nome,c.cidade,p.status
FROM EX_PEDIDO3 p JOIN EX_CLIENTE3 c ON c.cid=p.cid ORDER BY p.pid;
```

**Resultado:** 3 linhas. Depois da decomposição: o cliente 6 (Fabio) foi cadastrado sem pedido; apagar o pedido 103 manteve o cliente 2 (Bruno); atualizar a cidade do cliente 1 mudou em um único lugar e os dois pedidos dele passaram a mostrar a nova cidade.

## BCNF: caso que a 3FN não resolve

**Relação:** `ALOCACAO(aluno,disciplina,professor)`.
**Regras:** `(aluno,disciplina) → professor` e `professor → disciplina` (cada professor leciona uma única disciplina; uma disciplina pode ter vários professores).
**Chaves candidatas:** `(aluno,disciplina)` e `(aluno,professor)`. Todos os atributos são primos, então a relação está em 3FN.
**Forma normal violada:** BCNF, porque `professor → disciplina` tem determinante (`professor`) que não é superchave. A redundância aparece: Marcos → BD se repete em duas linhas (`vezes = 2`).

**Relação original com as duas chaves:**

```sql
CREATE TABLE EX_ALOCACAO (
  aluno VARCHAR(50) NOT NULL, disciplina VARCHAR(50) NOT NULL, professor VARCHAR(50) NOT NULL,
  PRIMARY KEY (aluno,professor),
  UNIQUE KEY uq_exaloc_aluno_disc (aluno,disciplina)
) ENGINE=InnoDB;
```

Nela, a tentativa de inserir `('Ana','BD','Lia')` foi rejeitada pela chave `UNIQUE (aluno,disciplina)` (aviso `1062 Duplicate entry 'Ana-BD'`); a tabela continuou com 3 linhas.

**Decomposição proposta:**

```sql
CREATE TABLE EX_PROFESSOR_DISCIPLINA (
  professor VARCHAR(50) PRIMARY KEY, disciplina VARCHAR(50) NOT NULL
) ENGINE=InnoDB;
```

```sql
CREATE TABLE EX_ALUNO_PROFESSOR (
  aluno VARCHAR(50) NOT NULL, professor VARCHAR(50) NOT NULL,
  PRIMARY KEY (aluno,professor),
  CONSTRAINT fk_exaluprof_prof FOREIGN KEY (professor) REFERENCES EX_PROFESSOR_DISCIPLINA(professor)
) ENGINE=InnoDB;
```

**Reconstrução:**

```sql
SELECT ap.aluno,pd.disciplina,ap.professor
FROM EX_ALUNO_PROFESSOR ap JOIN EX_PROFESSOR_DISCIPLINA pd ON pd.professor=ap.professor
ORDER BY ap.aluno,pd.disciplina;
```

**Decomposição sem perda:** a interseção das duas relações é `professor`, que é a chave de `PROFESSOR_DISCIPLINA`. Na instância testada, a reconstrução teve 3 linhas e as comparações nos dois sentidos deram `so_na_reconstrucao = 0` e `so_no_original = 0`.

**Contraexemplo (dependência não preservada pelas restrições locais):** na decomposição, o `INSERT INTO EX_ALUNO_PROFESSOR VALUES ('Ana','Lia');` foi **aceito sem erro**, embora Ana já tivesse Marcos em BD. A reconstrução passou a mostrar `Ana, BD, Lia` e `Ana, BD, Marcos`, o que viola `(aluno,disciplina) → professor`. As chaves das duas tabelas não impedem isso, então é preciso uma validação adicional, por exemplo:

```sql
SELECT ap.aluno,pd.disciplina,COUNT(DISTINCT ap.professor) AS professores
FROM EX_ALUNO_PROFESSOR ap JOIN EX_PROFESSOR_DISCIPLINA pd ON pd.professor=ap.professor
GROUP BY ap.aluno,pd.disciplina HAVING COUNT(DISTINCT ap.professor)>1;
```

Resultado: `Ana, BD, 2`. Portanto, a decomposição em BCNF eliminou a redundância e foi sem perda, mas **não preservou todas as dependências** por restrições locais. Não se pode afirmar que toda decomposição BCNF preserva dependências.

## Critério de entrega

Para cada caso estão indicados: chaves candidatas, dependências, forma normal violada, DDL proposto, consultas de reconstrução e o resultado observado na execução. A forma normal foi determinada a partir das dependências funcionais assumidas, e não pela quantidade de tabelas criadas.
