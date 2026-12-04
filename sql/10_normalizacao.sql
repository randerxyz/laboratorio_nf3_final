-- 10_normalizacao.sql: casos de 1FN, 2FN, 3FN e BCNF (tabelas EX_ em nf3_lab)
-- e demonstracao de PF/PJ em transacao (desfeita com ROLLBACK).
USE nf3_lab;
SET FOREIGN_KEY_CHECKS=0;
DROP TABLE IF EXISTS EX_VENDA_BRUTA,EX_VENDA_ITEM_1FN,EX_MATRICULA,EX_ALUNO,EX_CURSO,
  EX_PEDIDO3,EX_CLIENTE3,EX_PEDIDO_REDUNDANTE,EX_ALUNO_PROFESSOR,EX_PROFESSOR_DISCIPLINA,EX_ALOCACAO;
SET FOREIGN_KEY_CHECKS=1;

SELECT '=== 1FN: antes (listas dentro de campos)' AS passo;
CREATE TABLE EX_VENDA_BRUTA (
  pid INT PRIMARY KEY, cid INT NOT NULL, nome VARCHAR(100) NOT NULL, cidade VARCHAR(100) NOT NULL,
  produtos VARCHAR(50) NOT NULL, quantidades VARCHAR(50) NOT NULL
) ENGINE=InnoDB;
INSERT INTO EX_VENDA_BRUTA VALUES (101,1,'Ana','Catalao','10,20','1,2');
SELECT * FROM EX_VENDA_BRUTA;
SELECT '--- busca pelo produto 2 (nao existe) usando LIKE: devolve o pedido por engano' AS passo;
SELECT pid FROM EX_VENDA_BRUTA WHERE produtos LIKE '%2%';

SELECT '=== 1FN: depois (uma linha por item, valores atomicos)' AS passo;
CREATE TABLE EX_VENDA_ITEM_1FN (
  pid INT NOT NULL, cid INT NOT NULL, nome VARCHAR(100) NOT NULL, cidade VARCHAR(100) NOT NULL,
  rid INT NOT NULL, qtd INT NOT NULL CHECK (qtd>0),
  PRIMARY KEY (pid,rid)
) ENGINE=InnoDB;
INSERT INTO EX_VENDA_ITEM_1FN VALUES (101,1,'Ana','Catalao',10,1),(101,1,'Ana','Catalao',20,2);
SELECT * FROM EX_VENDA_ITEM_1FN ORDER BY rid;
SELECT '--- busca pelo produto 2: nenhuma linha' AS passo;
SELECT pid FROM EX_VENDA_ITEM_1FN WHERE rid=2;
SELECT '--- busca pelo produto 20: correta' AS passo;
SELECT pid,qtd FROM EX_VENDA_ITEM_1FN WHERE rid=20;
SELECT '--- ainda ha redundancia (pid -> cid,nome,cidade depende so de parte da chave): vai para 2FN/3FN' AS passo;
SELECT pid,cid,nome,cidade,COUNT(*) AS linhas_repetidas FROM EX_VENDA_ITEM_1FN GROUP BY pid,cid,nome,cidade;

SELECT '=== 2FN: ALUNO, CURSO e MATRICULA' AS passo;
CREATE TABLE EX_ALUNO (
  matricula_aluno INT PRIMARY KEY, nome_aluno VARCHAR(100) NOT NULL
) ENGINE=InnoDB;
CREATE TABLE EX_CURSO (
  codigo_curso VARCHAR(10) PRIMARY KEY, nome_curso VARCHAR(100) NOT NULL
) ENGINE=InnoDB;
CREATE TABLE EX_MATRICULA (
  matricula_aluno INT NOT NULL, codigo_curso VARCHAR(10) NOT NULL, situacao VARCHAR(20) NOT NULL,
  PRIMARY KEY (matricula_aluno,codigo_curso),
  CONSTRAINT fk_exmat_aluno FOREIGN KEY (matricula_aluno) REFERENCES EX_ALUNO(matricula_aluno),
  CONSTRAINT fk_exmat_curso FOREIGN KEY (codigo_curso) REFERENCES EX_CURSO(codigo_curso)
) ENGINE=InnoDB;
INSERT INTO EX_ALUNO VALUES (2024001,'Marina'),(2024002,'Paulo');
INSERT INTO EX_CURSO VALUES ('BD','Banco de Dados'),('RED','Redes');
INSERT INTO EX_MATRICULA VALUES
  (2024001,'BD','APROVADO'),(2024001,'RED','CURSANDO'),(2024002,'BD','CURSANDO'),(2024002,'RED','REPROVADO');
SELECT '--- juncao sem perda: reconstroi a relacao MATRICULA original (4 linhas)' AS passo;
SELECT m.matricula_aluno,a.nome_aluno,m.codigo_curso,c.nome_curso,m.situacao
FROM EX_MATRICULA m
JOIN EX_ALUNO a ON a.matricula_aluno=m.matricula_aluno
JOIN EX_CURSO c ON c.codigo_curso=m.codigo_curso
ORDER BY m.matricula_aluno,m.codigo_curso;
SELECT '--- manutencao: um unico UPDATE muda o nome do curso para todos os alunos' AS passo;
UPDATE EX_CURSO SET nome_curso='Banco de Dados Relacional' WHERE codigo_curso='BD';
SELECT m.matricula_aluno,m.codigo_curso,c.nome_curso
FROM EX_MATRICULA m JOIN EX_CURSO c ON c.codigo_curso=m.codigo_curso
WHERE m.codigo_curso='BD' ORDER BY m.matricula_aluno;

SELECT '=== 3FN: antes (PEDIDO_REDUNDANTE) e anomalias' AS passo;
CREATE TABLE EX_PEDIDO_REDUNDANTE (
  pid INT PRIMARY KEY, cid INT NOT NULL, nome VARCHAR(100) NOT NULL, cidade VARCHAR(100) NOT NULL,
  status VARCHAR(12) NOT NULL
) ENGINE=InnoDB;
INSERT INTO EX_PEDIDO_REDUNDANTE VALUES
  (101,1,'Ana','Catalao','CONCLUIDO'),(102,1,'Ana','Catalao','PENDENTE'),(103,2,'Bruno','Paracatu','CONCLUIDO');
SELECT '--- anomalia de atualizacao: mudar a cidade em UMA linha deixa o cliente 1 com duas cidades' AS passo;
UPDATE EX_PEDIDO_REDUNDANTE SET cidade='Goiania' WHERE pid=101;
SELECT cid,COUNT(DISTINCT cidade) AS cidades_distintas FROM EX_PEDIDO_REDUNDANTE
GROUP BY cid HAVING COUNT(DISTINCT cidade)>1;
SELECT '--- anomalia de exclusao: apagar o unico pedido do cliente 2 apaga o proprio cliente' AS passo;
DELETE FROM EX_PEDIDO_REDUNDANTE WHERE pid=103;
SELECT COUNT(*) AS linhas_do_cliente_2 FROM EX_PEDIDO_REDUNDANTE WHERE cid=2;
SELECT '--- anomalia de insercao: nao ha como cadastrar um cliente sem pedido (pid e a chave)' AS passo;

SELECT '=== 3FN: depois (CLIENTE separado de PEDIDO)' AS passo;
CREATE TABLE EX_CLIENTE3 (
  cid INT PRIMARY KEY, nome VARCHAR(100) NOT NULL, cidade VARCHAR(100) NOT NULL
) ENGINE=InnoDB;
CREATE TABLE EX_PEDIDO3 (
  pid INT PRIMARY KEY, cid INT NOT NULL, status VARCHAR(12) NOT NULL,
  CONSTRAINT fk_expedido3_cliente FOREIGN KEY (cid) REFERENCES EX_CLIENTE3(cid)
) ENGINE=InnoDB;
INSERT INTO EX_CLIENTE3 VALUES (1,'Ana','Catalao'),(2,'Bruno','Paracatu'),(6,'Fabio','Anapolis');
INSERT INTO EX_PEDIDO3 VALUES (101,1,'CONCLUIDO'),(102,1,'PENDENTE'),(103,2,'CONCLUIDO');
SELECT '--- insercao: cliente 6 cadastrado sem pedido (agora e possivel)' AS passo;
SELECT cid,nome,cidade FROM EX_CLIENTE3 WHERE cid=6;
SELECT '--- reconstrucao por juncao (3 linhas)' AS passo;
SELECT p.pid,c.cid,c.nome,c.cidade,p.status
FROM EX_PEDIDO3 p JOIN EX_CLIENTE3 c ON c.cid=p.cid ORDER BY p.pid;
SELECT '--- exclusao: apagar o pedido 103 preserva o cliente 2' AS passo;
DELETE FROM EX_PEDIDO3 WHERE pid=103;
SELECT cid,nome,cidade FROM EX_CLIENTE3 WHERE cid=2;
SELECT '--- atualizacao: a cidade fica em um unico lugar' AS passo;
UPDATE EX_CLIENTE3 SET cidade='Goiania' WHERE cid=1;
SELECT p.pid,c.nome,c.cidade FROM EX_PEDIDO3 p JOIN EX_CLIENTE3 c ON c.cid=p.cid WHERE c.cid=1 ORDER BY p.pid;

SELECT '=== BCNF: ALOCACAO(aluno,disciplina,professor) antes da decomposicao' AS passo;
CREATE TABLE EX_ALOCACAO (
  aluno VARCHAR(50) NOT NULL, disciplina VARCHAR(50) NOT NULL, professor VARCHAR(50) NOT NULL,
  PRIMARY KEY (aluno,professor),
  UNIQUE KEY uq_exaloc_aluno_disc (aluno,disciplina)
) ENGINE=InnoDB;
INSERT INTO EX_ALOCACAO VALUES ('Ana','BD','Marcos'),('Bia','BD','Marcos'),('Ana','Redes','Joao');
SELECT * FROM EX_ALOCACAO ORDER BY aluno,disciplina;
SELECT '--- redundancia: professor -> disciplina aparece repetido (Marcos -> BD em duas linhas)' AS passo;
SELECT professor,disciplina,COUNT(*) AS vezes FROM EX_ALOCACAO GROUP BY professor,disciplina ORDER BY professor;
SELECT '--- na tabela original, a regra (aluno,disciplina) -> professor e protegida pela chave UNIQUE' AS passo;
INSERT IGNORE INTO EX_ALOCACAO VALUES ('Ana','BD','Lia');
SHOW WARNINGS;
SELECT COUNT(*) AS linhas_apos_tentativa FROM EX_ALOCACAO;

SELECT '=== BCNF: decomposicao PROFESSOR_DISCIPLINA + ALUNO_PROFESSOR' AS passo;
CREATE TABLE EX_PROFESSOR_DISCIPLINA (
  professor VARCHAR(50) PRIMARY KEY, disciplina VARCHAR(50) NOT NULL
) ENGINE=InnoDB;
CREATE TABLE EX_ALUNO_PROFESSOR (
  aluno VARCHAR(50) NOT NULL, professor VARCHAR(50) NOT NULL,
  PRIMARY KEY (aluno,professor),
  CONSTRAINT fk_exaluprof_prof FOREIGN KEY (professor) REFERENCES EX_PROFESSOR_DISCIPLINA(professor)
) ENGINE=InnoDB;
INSERT INTO EX_PROFESSOR_DISCIPLINA VALUES ('Marcos','BD'),('Lia','BD'),('Joao','Redes');
INSERT INTO EX_ALUNO_PROFESSOR VALUES ('Ana','Marcos'),('Bia','Marcos'),('Ana','Joao');
SELECT '--- reconstrucao por juncao (3 linhas)' AS passo;
SELECT ap.aluno,pd.disciplina,ap.professor
FROM EX_ALUNO_PROFESSOR ap JOIN EX_PROFESSOR_DISCIPLINA pd ON pd.professor=ap.professor
ORDER BY ap.aluno,pd.disciplina;
SELECT '--- decomposicao sem perda: linhas da reconstrucao que nao existem no original (esperado 0) e vice-versa (esperado 0)' AS passo;
SELECT COUNT(*) AS so_na_reconstrucao FROM (
  SELECT ap.aluno,pd.disciplina,ap.professor
  FROM EX_ALUNO_PROFESSOR ap JOIN EX_PROFESSOR_DISCIPLINA pd ON pd.professor=ap.professor
) r LEFT JOIN EX_ALOCACAO o ON o.aluno=r.aluno AND o.disciplina=r.disciplina AND o.professor=r.professor
WHERE o.aluno IS NULL;
SELECT COUNT(*) AS so_no_original FROM EX_ALOCACAO o LEFT JOIN (
  SELECT ap.aluno,pd.disciplina,ap.professor
  FROM EX_ALUNO_PROFESSOR ap JOIN EX_PROFESSOR_DISCIPLINA pd ON pd.professor=ap.professor
) r ON o.aluno=r.aluno AND o.disciplina=r.disciplina AND o.professor=r.professor
WHERE r.aluno IS NULL;

SELECT '=== BCNF: contraexemplo, (aluno,disciplina) -> professor NAO e preservada pelas chaves locais' AS passo;
INSERT INTO EX_ALUNO_PROFESSOR VALUES ('Ana','Lia');
SELECT '--- o INSERT acima foi aceito sem erro; Ana (que ja tinha Marcos em BD) agora tem Lia em BD tambem' AS passo;
SELECT ap.aluno,pd.disciplina,ap.professor
FROM EX_ALUNO_PROFESSOR ap JOIN EX_PROFESSOR_DISCIPLINA pd ON pd.professor=ap.professor
ORDER BY ap.aluno,pd.disciplina,ap.professor;
SELECT '--- validacao adicional necessaria: aluno+disciplina com mais de um professor' AS passo;
SELECT ap.aluno,pd.disciplina,COUNT(DISTINCT ap.professor) AS professores
FROM EX_ALUNO_PROFESSOR ap JOIN EX_PROFESSOR_DISCIPLINA pd ON pd.professor=ap.professor
GROUP BY ap.aluno,pd.disciplina HAVING COUNT(DISTINCT ap.professor)>1;

SELECT '=== PF/PJ: FKs nao garantem totalidade nem disjuncao (demonstracao em transacao, desfeita)' AS passo;
USE loja_cerrado;
START TRANSACTION;
INSERT INTO CLIENTE_PF VALUES (5,'90000000005');
SELECT '--- disjuncao violada: o cliente 5 (Eva) ja era PJ e agora tambem e PF' AS passo;
SELECT c.cid,c.nome,(pf.cid IS NOT NULL) AS e_pf,(pj.cid IS NOT NULL) AS e_pj
FROM CLIENTE c LEFT JOIN CLIENTE_PF pf ON pf.cid=c.cid LEFT JOIN CLIENTE_PJ pj ON pj.cid=c.cid
WHERE c.cid=5;
INSERT INTO CLIENTE VALUES (6,'Fabio','Anapolis');
SELECT '--- totalidade violada: cliente 6 existe sem ser PF nem PJ' AS passo;
SELECT c.cid,c.nome,(pf.cid IS NOT NULL) AS e_pf,(pj.cid IS NOT NULL) AS e_pj
FROM CLIENTE c LEFT JOIN CLIENTE_PF pf ON pf.cid=c.cid LEFT JOIN CLIENTE_PJ pj ON pj.cid=c.cid
WHERE pf.cid IS NULL AND pj.cid IS NULL;
ROLLBACK;
SELECT '--- apos ROLLBACK: dados originais restaurados (5 clientes, 4 PF, 1 PJ)' AS passo;
SELECT (SELECT COUNT(*) FROM CLIENTE) AS clientes,(SELECT COUNT(*) FROM CLIENTE_PF) AS pf,(SELECT COUNT(*) FROM CLIENTE_PJ) AS pj;
