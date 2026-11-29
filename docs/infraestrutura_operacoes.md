# Infraestrutura e Operações – Documentação do DBA

**Autor:** Alex Farias  
**Banco:** `loja_virtual` (MySQL 8.0)

Este documento reúne o planejamento de infraestrutura e operação do banco de dados: arquitetura, backup e recuperação de desastres, capacidade, segurança e acessos (incluindo LGPD/GDPR) e acordo de nível de serviço (SLA).

> **Importante: o que é real e o que é proposta.** O projeto roda hoje em **uma única instância MySQL em uma máquina de desenvolvimento**. A arquitetura de produção, as estimativas de capacidade, a estratégia de backup e o SLA descritos aqui são um **planejamento proposto** para uma operação real da loja, baseado em premissas declaradas. A seção 6 informa o status de cada item.

## Sumário

1. [Diagrama de arquitetura](#1-diagrama-de-arquitetura)
2. [Estratégia de backup e restore](#2-estratégia-de-backup-e-restore)
3. [Planejamento de capacidade](#3-planejamento-de-capacidade-capacity-planning)
4. [Política de segurança e acessos](#4-política-de-segurança-e-acessos)
5. [Acordo de nível de serviço (SLA)](#5-acordo-de-nível-de-serviço-sla)
6. [Status e limitações](#6-status-e-limitações)

---

## 1. Diagrama de arquitetura

### 1.1 Ambiente atual (desenvolvimento)

| Item | Valor |
|---|---|
| SGBD | MySQL Community Server **8.0.46** |
| Sistema operacional | Windows (máquina do autor) |
| Instâncias | **1** (sem réplica e sem cluster) |
| Acesso | `localhost`, porta **3306** |
| Conjunto de caracteres do servidor | `utf8mb4` |
| Ferramentas | MySQL Command Line Client, MySQL Workbench |
| Código-fonte | Scripts em `schema/`, versionados no GitHub |

### 1.2 Arquitetura proposta para produção

Topologia com **um primário e uma réplica** (replicação assíncrona), três redes separadas e acesso administrativo apenas por VPN.

```mermaid
flowchart TB
    U["Usuários<br/>(navegador / app)"] -->|"HTTPS 443"| LB["Balanceador + Firewall"]

    subgraph DMZ["Rede pública (DMZ) 10.0.1.0/24"]
        LB --> APP1["app-01<br/>servidor de aplicação"]
        LB --> APP2["app-02<br/>servidor de aplicação"]
    end

    subgraph DADOS["Rede privada de dados 10.0.2.0/24"]
        DBP[("db-pri-01<br/>MySQL primário<br/>leitura e escrita")]
        DBR[("db-rep-01<br/>MySQL réplica<br/>somente leitura")]
        DBP -->|"replicação assíncrona"| DBR
    end

    APP1 -->|"3306 TLS"| DBP
    APP2 -->|"3306 TLS"| DBP
    APP1 -.->|"leituras e relatórios"| DBR
    APP2 -.->|"leituras e relatórios"| DBR

    subgraph GESTAO["Rede de gestão 10.0.3.0/24"]
        BKP["bkp-01<br/>servidor de backup"]
        MON["mon-01<br/>monitoramento"]
        BAS["bastion / VPN"]
    end

    DBR -->|"dump completo diário"| BKP
    DBP -->|"binlogs a cada 15 min"| BKP
    MON -.->|"métricas"| DBP
    MON -.->|"métricas"| DBR
    DBA["DBA"] -->|"VPN + SSH"| BAS
    BAS -->|"22 / 3306"| DBP
    BKP -->|"cópia externa criptografada"| EXT["Armazenamento externo<br/>(outra região)"]
```

### 1.3 Inventário de servidores (cenário "Crescimento")

| Servidor | Função | Instância | Rede e IP (proposto) | Recursos |
|---|---|---|---|---|
| `app-01`, `app-02` | Aplicação da loja | n/a | DMZ: 10.0.1.11 e 10.0.1.12 | 2 vCPU, 4 GB RAM |
| `db-pri-01` | **MySQL primário** (leitura e escrita) | 1 instância MySQL 8.0, porta 3306 | Dados: 10.0.2.11 | 4 vCPU, 8 GB RAM, 50 GB SSD |
| `db-rep-01` | **MySQL réplica** (`super_read_only`), origem dos backups e relatórios | 1 instância MySQL 8.0, porta 3306 | Dados: 10.0.2.12 | 4 vCPU, 8 GB RAM, 50 GB SSD |
| `bkp-01` | Armazenamento dos backups | n/a | Gestão: 10.0.3.11 | 2 vCPU, 4 GB RAM, 200 GB |
| `mon-01` | Monitoramento e alertas | n/a | Gestão: 10.0.3.12 | 2 vCPU, 4 GB RAM |
| `bastion` | Acesso administrativo (VPN + SSH) | n/a | Gestão: 10.0.3.10 | 1 vCPU, 2 GB RAM |

**Clusters:** não há cluster nesta fase. A réplica assíncrona dá cópia quente dos dados e permite a promoção manual (seção 2.6). Se o negócio exigir disponibilidade acima de 99,9% ou failover automático, a evolução é um **MySQL InnoDB Cluster** (3 nós com Group Replication e MySQL Router).

### 1.4 Regras de rede (firewall)

Política padrão: **negar tudo**; só passa o que está na tabela.

| Origem | Destino | Porta | Finalidade |
|---|---|---|---|
| Internet | Balanceador | 443 | Acesso dos clientes à loja |
| Balanceador | `app-01`, `app-02` | porta da aplicação | Encaminhamento das requisições |
| `app-01`, `app-02` | `db-pri-01` | 3306 (TLS) | Leitura e escrita (conta `role_aplicacao`) |
| `app-01`, `app-02` | `db-rep-01` | 3306 (TLS) | Consultas de leitura |
| `db-pri-01` | `db-rep-01` | 3306 | Replicação |
| `bkp-01` | `db-rep-01` | 3306 (TLS) | Dump completo (conta `role_backup`) |
| `bkp-01` | `db-pri-01` | 22 | Cópia dos binlogs |
| `mon-01` | servidores de banco | 3306 e porta do exporter | Métricas |
| Bastion | servidores de banco | 22 e 3306 | Administração |
| Internet | **qualquer servidor de banco** | **bloqueado** | O banco nunca é exposto à internet |

---

## 2. Estratégia de backup e restore

### 2.1 Objetivos de recuperação

| Sigla | Significado | Meta (aplicação crítica) |
|---|---|---|
| **RPO** | *Recovery Point Objective*: quanta perda de dados é aceitável | **até 15 minutos** |
| **RTO** | *Recovery Time Objective*: quanto tempo para voltar a operar | **até 4 horas** |

A meta de RPO de 15 minutos é atingida pela cópia dos *binary logs* (log binário) a cada 15 minutos. No MySQL 8.0, o log binário vem habilitado por padrão (`SHOW VARIABLES LIKE 'log_bin';`).

### 2.2 Tipos de backup

| Tipo | O que copia | No MySQL |
|---|---|---|
| **Completo** | Todo o banco | `mysqldump` (lógico); ou Percona XtraBackup / MySQL Enterprise Backup (físico) |
| **Incremental** | O que mudou desde o **último backup de qualquer tipo** | **Binary logs**, que também permitem recuperar até um minuto exato (*point-in-time recovery*, PITR) |
| **Diferencial** | O que mudou desde o **último backup completo** | Não existe no `mysqldump`. Existe no XtraBackup (incremental com base no último completo) |

### 2.3 Agenda e retenção

| Backup | Ferramenta | Frequência | Origem | Retenção |
|---|---|---|---|---|
| Completo lógico | `mysqldump` | **Diário, 01:00** | Réplica | 7 diários + 4 semanais (domingos) + 12 mensais (dia 1º) |
| Incremental (binlogs) | `rsync`/`scp` dos arquivos `binlog.*` | **A cada 15 min** (com `FLUSH BINARY LOGS` antes) | Primário | 14 dias na cópia externa; 7 dias no servidor (`binlog_expire_logs_seconds = 604800`) |
| Diferencial | XtraBackup incremental sobre o completo semanal | Diário, 03:30 | Réplica | 4 semanas. **Opcional**: só vale a pena quando o banco passar de 50 GB. No volume atual (seção 3) o completo diário já é rápido |
| Teste de restauração | Restore em servidor isolado | **Mensal** | `bkp-01` | Resultado registrado |

**Regra 3-2-1:** 3 cópias dos dados (produção + 2 backups), em 2 mídias diferentes, com 1 cópia **fora do local** (outra região). Todos os backups são **criptografados** (por exemplo, `gpg` ou `openssl`) antes de sair do servidor.

**Convenção de nome:** `loja_virtual_AAAA-MM-DD_HHMM.sql.gz`.

### 2.4 Comandos de backup

Conta usada: `backup_user`, com o perfil `role_backup` (seção 4).

**Completo lógico (Linux):**
```bash
mysqldump -u backup_user -p \
  --single-transaction --routines --triggers --events \
  --source-data=2 --no-tablespaces \
  --databases loja_virtual \
  | gzip > /backup/loja_virtual_$(date +%F_%H%M).sql.gz
```
- `--single-transaction`: cópia consistente sem bloquear o banco (InnoDB).
- `--routines --triggers --events`: inclui procedures, função, trigger e eventos.
- `--source-data=2`: grava no cabeçalho a posição do log binário no momento do backup, que serve de ponto de partida para o PITR.

**Incremental (binlogs):**
```bash
mysql -u backup_user -p -e "FLUSH BINARY LOGS;"
rsync -a /var/lib/mysql/binlog.* bkp-01:/backup/binlogs/
```

**Verificação de integridade** (após cada backup):
```bash
gunzip -t /backup/loja_virtual_2026-12-01_0100.sql.gz && echo "arquivo íntegro"
```

### 2.5 Restore (recuperação)

**Restauração completa:**
```bash
gunzip < loja_virtual_2026-12-01_0100.sql.gz | mysql -u root -p
```
Como o dump foi feito com `--databases`, ele já contém `CREATE DATABASE` e `USE`.

**Recuperação até um ponto no tempo (PITR):** restaura o completo e reaplica os binlogs até o instante desejado.
```bash
# 1. posição inicial: vem do cabeçalho do dump
grep -m1 "CHANGE REPLICATION SOURCE TO" loja_virtual_2026-12-01_0100.sql

# 2. reaplicar os binlogs, parando um pouco antes do erro
mysqlbinlog --start-position=157 --stop-datetime="2026-12-01 14:29:59" \
  binlog.000123 binlog.000124 | mysql -u root -p
```
Para parar **exatamente antes** de um comando destrutivo (por exemplo, um `DROP TABLE` por engano), localize a posição dele com `mysqlbinlog --verbose binlog.000124 | grep -n "DROP"` e use `--stop-position`.

### 2.6 Recuperação de desastres (Disaster Recovery)

**Cenários cobertos:**

| Cenário | Estratégia | RPO / RTO esperados |
|---|---|---|
| **A.** Erro humano (`DROP`, `DELETE` sem `WHERE`) | PITR em servidor temporário; extrair os dados corretos e devolvê-los à produção | RPO ≈ 0, RTO 1 a 2 h |
| **B.** Perda do servidor primário | **Promover a réplica** a primário | RPO de segundos a minutos, RTO ≈ 30 min |
| **C.** Perda de todo o ambiente (incêndio, ransomware) | Recriar servidores e restaurar da **cópia externa** (completo + binlogs) | RPO ≤ 15 min, RTO ≤ 4 h |
| **D.** Corrupção lógica silenciosa | Restaurar um completo anterior em ambiente isolado, comparar e corrigir | RTO de 4 a 8 h |

**Passo a passo (cenário C, o pior caso):**

1. **Declarar o incidente**, registrar o horário e comunicar os responsáveis (seção 5.4).
2. **Conter:** colocar a aplicação em modo de manutenção, para ninguém gravar dados durante a recuperação.
3. **Avaliar** o que foi perdido e escolher o **último backup íntegro** e os binlogs seguintes.
4. **Provisionar** o novo servidor com a **mesma versão** do MySQL (8.0.x), aplicando a configuração de referência (seção 3.6).
5. **Baixar e decifrar** os backups da cópia externa.
6. **Restaurar o completo:**
   ```bash
   gunzip < loja_virtual_AAAA-MM-DD_HHMM.sql.gz | mysql -u root -p
   ```
7. **Reaplicar os binlogs** até o último disponível (ou até o instante desejado), conforme a seção 2.5.
8. **Recriar os perfis e usuários:** executar `schema/08_seguranca_roles.sql` e criar as contas reais (os dados de `mysql.user` não estão no dump do banco `loja_virtual`).
9. **Validar:**
   ```sql
   SHOW FULL TABLES;                         -- 6 tabelas e 3 views
   SHOW FUNCTION STATUS WHERE Db='loja_virtual';
   SHOW TRIGGERS;
   SELECT COUNT(*) FROM pedidos;             -- comparar com o último valor conhecido
   SELECT * FROM vw_pedidos_detalhados LIMIT 5;
   CALL sp_relatorio_vendas(CURDATE() - INTERVAL 7 DAY, CURDATE());
   ```
10. **Reaplicar as anonimizações** de titulares solicitadas depois do backup (seção 4.7), para não "ressuscitar" dados já eliminados.
11. **Reativar** a aplicação, apontando para o novo primário, e **recriar a réplica**.
12. **Registrar** os horários (início, fim, perda de dados) e fazer o **relatório pós-incidente**, comparando com RPO e RTO.

**Cenário B (promover a réplica):**
```sql
-- na réplica db-rep-01
STOP REPLICA;
RESET REPLICA ALL;
SET GLOBAL super_read_only = OFF;
SET GLOBAL read_only = OFF;
```
Depois, apontar a aplicação para `db-rep-01` e montar uma nova réplica a partir dele.

### 2.7 Testes e monitoramento dos backups

- **Teste mensal de restauração** em servidor isolado, medindo o tempo (evidência do RTO).
- Alerta se o backup diário **não terminar** até 02:00, ou se o arquivo for **muito menor** que o anterior.
- Alerta se os binlogs não forem copiados por mais de 30 minutos.
- Backups **nunca** vão para o Git: contêm dados pessoais.

### 2.8 Teste de backup e restore no ambiente atual (Windows)

Este teste foi feito na máquina de desenvolvimento, que só tem dados de exemplo. **Regra de ouro: um backup só vale depois de verificado.** A ordem é sempre *gerar, verificar, e só então simular o desastre*.

**Passo 1. Gerar o dump** (PowerShell). Use `--result-file`, porque o `>` do PowerShell grava o arquivo em UTF-16 e quebra a restauração. Se o caminho do MySQL na sua máquina for outro, ajuste-o.

```powershell
mkdir C:\backup
& "C:\Program Files\MySQL\MySQL Server 8.0\bin\mysqldump.exe" -u root -p --single-transaction --routines --triggers --events --no-tablespaces --databases loja_virtual --result-file=C:\backup\loja_virtual_teste.sql
```

**Passo 2. Verificar o arquivo antes de apagar qualquer coisa:**
```powershell
Get-Item C:\backup\loja_virtual_teste.sql | Select-Object Name, Length
Select-String -Path C:\backup\loja_virtual_teste.sql -Pattern "trg_pedidos_log_status","sp_adicionar_item","fn_total_pedido" | Select-Object -ExpandProperty Pattern
```
O arquivo deve ter vários KB e conter o trigger, a procedure e a função. Um arquivo de menos de 1 KB, só com o cabeçalho, significa que o dump falhou.

**Passo 3. Simular o desastre e restaurar** (MySQL Command Line Client, como `root`):
```sql
SELECT COUNT(*) FROM pedidos;
DROP DATABASE loja_virtual;                        -- simula o desastre
SET NAMES utf8mb4;
source C:/backup/loja_virtual_teste.sql
USE loja_virtual;
SHOW FULL TABLES;
SHOW TRIGGERS;
SHOW FUNCTION STATUS WHERE Db = 'loja_virtual';
SELECT COUNT(*) FROM pedidos;                      -- deve repetir o valor inicial
```

**Resultado do teste (29/11/2026):**

| Verificação | Esperado | Obtido |
|---|---|---|
| Tabelas e views | 6 tabelas e 3 views | 6 tabelas e 3 views |
| Trigger `trg_pedidos_log_status` | Recriado | Recriado (data de criação nova) |
| Função `fn_total_pedido` | Recriada | Recriada |
| Pedidos | 2 (valor antes do `DROP`) | 2 |

**Lição aprendida:** na primeira tentativa, o dump foi gerado **depois** do `DROP DATABASE`. O `mysqldump` respondeu `Unknown database 'loja_virtual'` e gravou apenas um cabeçalho de 785 bytes, e a "restauração" não trouxe nada. Nenhum dado se perdeu, porque o banco estava nos scripts versionados, mas o caso mostra por que o passo de verificação existe. Em produção, essa checagem é automática (seção 2.7).

**Limites do teste:** o tempo medido não representa o RTO de produção (o banco aqui é minúsculo), e o dump **não inclui os perfis e usuários**, que ficam no banco `mysql`. Por isso, depois de uma restauração em servidor novo, executa-se também o `schema/08_seguranca_roles.sql` (passo 8 da seção 2.6). Apague o arquivo `C:\backup\loja_virtual_teste.sql` ao terminar, e nunca o coloque na pasta do projeto.

---

## 3. Planejamento de capacidade (Capacity Planning)

### 3.1 Premissas

As previsões são **estimativas de ordem de grandeza**, baseadas nas tabelas do modelo e em premissas declaradas. Devem ser revistas com os números reais depois da entrada em produção.

| Premissa | Valor |
|---|---|
| Itens por pedido | 3 |
| Mudanças de status por pedido (registros no log) | 2 |
| Novos clientes | 1 a cada 10 pedidos |
| Tamanho médio de uma linha (dados + índices + sobrecarga do InnoDB) | pedido 120 B, item 150 B, log 100 B, cliente 200 B |
| Armazenamento por pedido completo | ≈ **790 bytes** (120 + 3×150 + 2×100 + 0,1×200) |
| Visitas por pedido (conversão de 2%) | 50 |
| Consultas por visita | 10 |
| Parcela do tráfego diário na hora de pico | 20% |
| Latência média por consulta | 20 ms |
| Unidade | decimal (1 GB = 1.000 MB) |

Cenários: **Base** (200 pedidos/dia), **Crescimento** (1.000/dia) e **Pico / campanha** (5.000/dia, como em uma Black Friday sustentada). O volume é mantido constante nos 5 anos, para isolar o efeito do tamanho.

### 3.2 Disco

| Cenário | Pedidos/dia | Pedidos/ano | Dados/ano | Dados em 5 anos | Binlogs (7 dias) | Backups (23 cópias) | Disco recomendado |
|---|---|---|---|---|---|---|---|
| Base | 200 | 73.000 | 58 MB | 288 MB | 3 MB | 1,7 GB | 20 GB |
| Crescimento | 1.000 | 365.000 | 288 MB | 1,4 GB | 17 MB | 8,3 GB | 50 GB |
| Pico / campanha | 5.000 | 1.825.000 | 1,4 GB | 7,2 GB | 83 MB | 41,5 GB | 100 GB |

- **Binlogs:** estimados em 3× o volume diário de dados, por 7 dias, porque o formato `ROW` grava as imagens das linhas. Reservar no mínimo 1 GB mesmo no cenário base.
- **Backups:** 23 cópias retidas (7 + 4 + 12), cada uma ocupando cerca de 25% do tamanho dos dados após a compressão. Ficam no `bkp-01`, e não no disco do banco.
- **Disco do banco:** deve ter pelo menos **3× o tamanho esperado em 5 anos**, para cobrir *undo*, *redo*, tabelas temporárias e crescimento dos índices. Os valores recomendados atendem a essa regra com folga.
- **Alertas:** aviso em **70%** de ocupação e crítico em **85%**.

**Conclusão:** o volume de dados da loja é pequeno. Discos de 20 a 100 GB cobrem pelo menos 5 anos em todos os cenários. O fator que mais pesa no disco é a retenção dos backups, não o banco.

### 3.3 Memória RAM, CPU e recursos

| Cenário | vCPU | RAM | `innodb_buffer_pool_size` | Disco (SSD) |
|---|---|---|---|---|
| Base | 2 | 4 GB | 2 GB | 20 GB |
| Crescimento | 4 | 8 GB | 5 GB | 50 GB |
| Pico / campanha | 8 | 16 GB | 10 GB | 100 GB |

- **`innodb_buffer_pool_size`:** cerca de 50% a 60% da RAM do servidor. A meta é manter nele os dados "quentes" (pedidos recentes, produtos e índices), com taxa de acerto acima de 99%.
- **Memória por conexão:** de 1 a 3 MB, em média. Com 400 conexões, são cerca de 1,2 GB além do *buffer pool*, que cabe na RAM prevista.
- **CPU:** meta de média abaixo de **60%** e picos abaixo de 80%. O banco da loja é mais limitado por memória e disco do que por CPU.

### 3.4 Concorrência

| Cenário | Consultas/dia | Consultas na hora de pico | Consultas/s no pico | Conexões ativas (média) | Com folga de 10× | Pool por servidor de aplicação (2 servidores) | `max_connections` |
|---|---|---|---|---|---|---|---|
| Base | 100.000 | 20.000 | 5,6 | 0,1 | 1,1 | 10 | 100 |
| Crescimento | 500.000 | 100.000 | 27,8 | 0,6 | 5,6 | 10 | 200 |
| Pico / campanha | 2.500.000 | 500.000 | 138,9 | 2,8 | 27,8 | 25 | 400 |

- **Escrita no pico:** no cenário "Pico / campanha" são 1.000 pedidos/hora, com cerca de 6 gravações por pedido (1 pedido, 3 itens, 2 mudanças de status). Isso dá aproximadamente **1,7 transações de escrita por segundo**, muito abaixo do que uma instância MySQL suporta.
- **Contenção de linhas:** `sp_adicionar_item` bloqueia a linha do pedido e a do produto (`FOR UPDATE`). Em promoções, **muitos clientes comprando o mesmo produto** farão fila nessa linha. Mitigações: transações curtas (já são), `innodb_lock_wait_timeout = 10` e **repetição automática** da operação na aplicação em caso de *deadlock* (erro 1213).
- **Leituras:** relatórios e consultas pesadas vão para a **réplica**, para não competir com as vendas.

### 3.5 Monitoramento e gatilhos de expansão

| Métrica | Alerta (atenção) | Crítico |
|---|---|---|
| Ocupação do disco | 70% | 85% |
| CPU (média de 10 min) | 70% | 85% |
| Conexões em uso / `max_connections` | 70% | 85% |
| Taxa de acerto do *buffer pool* | abaixo de 99% | abaixo de 95% |
| Atraso da replicação | acima de 60 s | acima de 300 s |
| Consultas lentas (`long_query_time = 1`) | mais de 10 por minuto | mais de 50 por minuto |
| *Deadlocks* | mais de 5 por hora | mais de 20 por hora |

**Revisão trimestral:** comparar o crescimento real com a previsão. Se qualquer métrica ficar em "atenção" por 2 semanas seguidas, mudar para o cenário de capacidade seguinte.

### 3.6 Parametrização de referência (`my.cnf`, cenário "Crescimento")

```ini
[mysqld]
# Segurança e rede
bind-address                = 10.0.2.11
require_secure_transport    = ON
local_infile                = OFF
skip_name_resolve           = ON

# Memória e conexões
innodb_buffer_pool_size     = 5G
max_connections             = 200
innodb_lock_wait_timeout    = 10

# Durabilidade (nenhuma perda de transação confirmada)
innodb_flush_log_at_trx_commit = 1
sync_binlog                    = 1

# Log binário (backup incremental e replicação)
log_bin                        = binlog
binlog_format                  = ROW
binlog_expire_logs_seconds     = 604800   # 7 dias

# Diagnóstico
slow_query_log              = ON
long_query_time             = 1
```

### 3.7 Qual servidor usar para cada tarefa

| Tarefa | Servidor |
|---|---|
| Vendas, cadastro, atualização de status | Primário |
| Relatórios, consultas do atendimento, exportações | Réplica |
| Backup completo | Réplica |
| Cópia dos binlogs | Primário |

---

## 4. Política de segurança e acessos

### 4.1 Princípios

1. **Menor privilégio:** cada pessoa e cada sistema recebe só o que precisa.
2. **Contas nominais:** nada de contas compartilhadas. O `root` só é usado em emergências.
3. **Perfis (roles) em vez de permissões individuais:** os privilégios são dados ao perfil, e o perfil ao usuário.
4. **Separação de ambientes:** o perfil de desenvolvedor existe apenas em desenvolvimento e homologação.
5. **Acesso ao banco só pela rede privada**, e administração só por VPN.

### 4.2 Perfis

Implementados em [`schema/08_seguranca_roles.sql`](../schema/08_seguranca_roles.sql), usando *roles* do MySQL 8.0.

| Perfil | Quem usa | Descrição |
|---|---|---|
| `role_dba` | Administrador do banco | Todos os privilégios no banco `loja_virtual` |
| `role_desenvolvedor` | Equipe de desenvolvimento | Leitura, escrita e alteração de estrutura. **Somente em desenvolvimento e homologação** |
| `role_aplicacao` | Conta de serviço da aplicação | Cadastra clientes e pedidos; mexe em estoque e itens **só pelas procedures** |
| `role_atendimento` | Equipe de suporte | Consulta quase tudo, corrige nome e telefone do cliente e executa as procedures de pedido |
| `role_analista` | Análise e relatórios | Vê vendas e estoque **sem acesso a dados pessoais** |
| `role_backup` | Conta do `mysqldump` | Somente leitura, mais os privilégios técnicos do backup |

### 4.3 Matriz de permissões

Legenda: **S** = SELECT, **I** = INSERT, **U** = UPDATE, **D** = DELETE, **X** = EXECUTE, **DDL** = criar e alterar estrutura, **—** = sem acesso. Entre parênteses, as colunas permitidas.

| Objeto | DBA | Desenvolvedor | Aplicação | Atendimento | Analista | Backup |
|---|---|---|---|---|---|---|
| `clientes` (dados pessoais) | todos | S I U D | S I U (nome, e-mail, telefone) | S U (nome, telefone) | **—** | S |
| `categorias` | todos | S I U D | S | S | S | S |
| `produtos` | todos | S I U D | S | S | S | S |
| `pedidos` | todos | S I U D | S I | S | S (id, cliente, data, status) | S |
| `itens_pedido` | todos | S I U D | S | S | S | S |
| `log_status_pedido` | todos | S I U D | — | S | — | S |
| `vw_pedidos_detalhados` (traz nome e e-mail) | todos | S | S | S | **—** | S |
| `vw_estoque_baixo` | todos | S | — | S | S | S |
| `vw_vendas_por_categoria` | todos | S | — | — | S | S |
| `sp_adicionar_item` | todos | X | X | X | — | — |
| `sp_atualizar_status` | todos | X | X | X | — | — |
| `sp_relatorio_vendas` | todos | X | X | — | X | — |
| `fn_total_pedido` | todos | X | X | — | X | — |
| Estrutura (DDL) | sim | **sim (só dev)** | — | — | — | — |
| Backup (privilégios técnicos) | — | — | — | — | — | sim |

**Pontos de destaque:**
- Só a **aplicação** e o **atendimento** alteram pedidos, e sempre pelas procedures, que validam estoque e status (regras RN11 a RN18).
- O **analista** nunca vê dados pessoais: não acessa `clientes` nem a view `vw_pedidos_detalhados`.
- Ninguém, exceto o DBA e o desenvolvedor (em dev), tem `DELETE`: apagar dados fica restrito.

### 4.4 Autenticação e rotatividade de senhas

| Item | Política |
|---|---|
| Plugin de autenticação | `caching_sha2_password` (padrão do MySQL 8.0) |
| Complexidade | Componente `validate_password`: política `STRONG`, mínimo de **12 caracteres** |
| Expiração (contas de pessoas) | **90 dias** (`PASSWORD EXPIRE INTERVAL 90 DAY`) |
| Rotação (contas de serviço) | **180 dias**, sem indisponibilidade, usando senha dupla |
| Histórico | Não reutilizar as últimas **5** senhas, nem senhas usadas nos últimos **365 dias** |
| Bloqueio | **5 tentativas** erradas bloqueiam a conta por 1 dia |
| Contas desligadas | Removidas no mesmo dia do desligamento |
| Revisão de acessos | **Trimestral**: conferir quem tem cada perfil |
| Armazenamento de segredos | Gerenciador de senhas ou cofre. **Nunca** no Git nem em código |

**Configuração:**
```sql
INSTALL COMPONENT 'file://component_validate_password';
SET PERSIST validate_password.policy = 'STRONG';
SET PERSIST validate_password.length = 12;
SET PERSIST default_password_lifetime = 90;
```

**Criação de uma conta de pessoa:**
```sql
CREATE USER 'ana.analista'@'%' IDENTIFIED BY '<SENHA_FORTE>'
  REQUIRE SSL
  PASSWORD EXPIRE INTERVAL 90 DAY
  PASSWORD HISTORY 5 PASSWORD REUSE INTERVAL 365 DAY
  FAILED_LOGIN_ATTEMPTS 5 PASSWORD_LOCK_TIME 1;
GRANT role_analista TO 'ana.analista'@'%';
SET DEFAULT ROLE role_analista TO 'ana.analista'@'%';
```

**Rotação da senha da aplicação sem parar o sistema:**
```sql
ALTER USER 'app_loja'@'10.0.1.%' IDENTIFIED BY '<NOVA_SENHA>' RETAIN CURRENT PASSWORD;
-- atualizar a aplicação com a nova senha e confirmar que funciona
ALTER USER 'app_loja'@'10.0.1.%' DISCARD OLD PASSWORD;
```

### 4.5 Proteção dos dados e da rede

- **Em trânsito:** TLS obrigatório (`require_secure_transport = ON`).
- **Em repouso:** disco criptografado no servidor (por exemplo, LUKS ou criptografia do provedor de nuvem) ou criptografia de tablespace do InnoDB. Os backups são criptografados antes da cópia externa.
- **Rede:** banco em rede privada, sem IP público; administração via VPN e bastion.
- **Superfície de ataque:** `local_infile = OFF`, sem usuários anônimos, `root` restrito a `localhost`.
- **Atualizações:** correções de segurança do MySQL aplicadas na janela de manutenção mensal (seção 5.5).

### 4.6 Auditoria

- O trigger `trg_pedidos_log_status` já registra **toda mudança de status** de pedido na tabela `log_status_pedido`.
- Registro de erros (`log_error`) e de consultas lentas ativados.
- Recomendado em produção: um plugin de auditoria de conexões e comandos (por exemplo, os de código aberto de Percona ou MariaDB, ou o MySQL Enterprise Audit), com retenção de logs de **12 meses**.
- Os logs de acesso a dados pessoais são revisados a cada trimestre, junto com a revisão de acessos.

### 4.7 Conformidade com LGPD e GDPR

> Esta seção é um **mapeamento técnico** e não substitui a análise de um profissional de direito. Prazos de guarda e bases legais devem ser confirmados com o jurídico da empresa.

**Inventário de dados pessoais:**

| Dado | Onde | Classificação | Observação |
|---|---|---|---|
| Nome | `clientes.nome` | Dado pessoal | Necessário para o pedido |
| E-mail | `clientes.email` | Dado pessoal | Identificação e contato |
| Telefone | `clientes.telefone` | Dado pessoal | Opcional |
| Histórico de compras | `pedidos.id_cliente` | Dado pessoal (liga a pessoa ao que comprou) | Protegido pelos perfis |

O banco **não guarda** dados pessoais sensíveis (saúde, biometria, religião etc.), nem CPF, endereço ou dados de cartão. Isso é **minimização de dados** na prática.

**Princípios e como o banco os atende:**

| Princípio (LGPD art. 6º / GDPR art. 5º) | Medida |
|---|---|
| Finalidade e necessidade | Só são coletados os dados necessários para processar pedidos |
| Segurança | Perfis com menor privilégio, TLS, criptografia, backups criptografados |
| Prevenção | Monitoramento, revisão trimestral de acessos |
| Responsabilização | Auditoria e `log_status_pedido`; este documento |
| Transparência | Aviso de privacidade ao cliente (responsabilidade da aplicação) |

**Direitos do titular (LGPD art. 18 / GDPR arts. 15 a 21):**

| Direito | Como o banco atende |
|---|---|
| Acesso e portabilidade | Consulta pelo e-mail do titular e exportação em formato estruturado (CSV ou JSON) |
| Correção | `UPDATE` pelo perfil `role_atendimento` (nome e telefone) |
| Eliminação | **Anonimização**: como os pedidos têm de ser mantidos pelos prazos legais, o cliente não é apagado; seus dados pessoais são irreversivelmente substituídos |
| Revogação de consentimento | Registrada na aplicação; reflete no cadastro |

**Procedimento de anonimização** (executado pelo DBA, com registro do pedido do titular):
```sql
UPDATE clientes
SET nome     = 'Cliente anonimizado',
    email    = CONCAT('anonimo-', id_cliente, '@anonimizado.invalid'),
    telefone = NULL
WHERE id_cliente = 5;
```
O pedido e o `id_cliente` permanecem, para a integridade do histórico de vendas, mas já não identificam ninguém.

**Backups e eliminação:** os backups antigos ainda contêm os dados anteriores à anonimização. Por isso, mantém-se uma **lista de titulares anonimizados** e, **depois de qualquer restauração**, as anonimizações são reaplicadas (passo 10 da seção 2.6). Os backups expiram pela política de retenção (no máximo 12 meses).

**Retenção:** clientes sem compras por mais tempo que o prazo definido pelo jurídico (por exemplo, 5 anos) são anonimizados.

**Incidente de segurança com dados pessoais:**

| Norma | Prazo para comunicar |
|---|---|
| **LGPD**, art. 48, e Resolução CD/ANPD nº 15/2024, art. 6º | **3 dias úteis** a partir do conhecimento de que o incidente afetou dados pessoais, à ANPD e aos titulares, quando houver risco ou dano relevante. Pode ser complementada em até **20 dias úteis**. O registro do incidente deve ser guardado por no mínimo **5 anos** |
| **GDPR**, art. 33 | **72 horas** para notificar a autoridade de proteção de dados |

**Responsáveis:** a empresa deve indicar um **encarregado (DPO)**, que é o canal com os titulares e com a ANPD.

**Diferenças gerais entre as normas:** a LGPD vale para o tratamento de dados no Brasil, ou de pessoas no Brasil, e a GDPR para dados de pessoas na União Europeia. Se a loja vender para a Europa, ambas se aplicam. As multas máximas são diferentes (a LGPD limita-se a 2% do faturamento, até R$ 50 milhões por infração; a GDPR chega a 20 milhões de euros ou 4% do faturamento global), mas as obrigações técnicas são muito parecidas.

### 4.8 Como testar os perfis no ambiente atual

1. Rode o script de perfis, no MySQL Command Line Client (como `root`):
   ```sql
   source C:/Users/Plague/Downloads/projeto-final/schema/08_seguranca_roles.sql
   SHOW GRANTS FOR role_analista;
   ```
2. Crie um usuário de teste (invente uma senha e **não a publique**):
   ```sql
   CREATE USER 'teste_analista'@'localhost' IDENTIFIED BY '<SENHA_DE_TESTE>';
   GRANT role_analista TO 'teste_analista'@'localhost';
   SET DEFAULT ROLE role_analista TO 'teste_analista'@'localhost';
   ```
3. Abra um novo terminal e entre com ele: `mysql -u teste_analista -p`. Depois, teste:
   ```sql
   USE loja_virtual;
   SELECT * FROM vw_estoque_baixo;                        -- funciona
   CALL sp_relatorio_vendas('2020-01-01', '2030-12-31');  -- funciona
   SELECT * FROM clientes;                                -- ERRO 1142: acesso negado
   SELECT * FROM vw_pedidos_detalhados;                   -- ERRO 1142: acesso negado
   ```
4. Remova o usuário de teste ao terminar: `DROP USER 'teste_analista'@'localhost';`

---

## 5. Acordo de nível de serviço (SLA)

### 5.1 Criticidade das aplicações

| Aplicação | Criticidade | Disponibilidade-alvo | RPO | RTO |
|---|---|---|---|---|
| **Loja virtual** (catálogo, pedidos, pagamento) | **Crítica** | 99,5% ao mês | 15 min | 4 h |
| **Painel de atendimento** (consulta e mudança de pedidos) | **Alta** | 99,0% ao mês | 15 min | 8 h |
| **Relatórios e análises** (views e `sp_relatorio_vendas`, na réplica) | **Média** | 98,0% ao mês | 24 h | 24 h |
| **Desenvolvimento e homologação** | **Baixa** | sem garantia | sem garantia | 72 h |

### 5.2 Disponibilidade

| Meta mensal | Indisponibilidade máxima em 30 dias |
|---|---|
| 99,5% (loja virtual) | **3 h 36 min** |
| 99,0% (atendimento) | 7 h 12 min |
| 98,0% (relatórios) | 14 h 24 min |

Fora do cálculo: manutenções programadas dentro da janela (seção 5.5) e falhas causadas por terceiros fora do controle da operação (provedor de internet do cliente, por exemplo).

### 5.3 Tempos máximos de resposta (desempenho)

Medidos no servidor do banco, no **percentil 95** (95% das execuções devem ser mais rápidas):

| Operação | Tempo máximo |
|---|---|
| Consulta por chave e consultas das views `vw_estoque_baixo` e `vw_pedidos_detalhados` (por pedido) | 100 ms |
| `sp_adicionar_item` e `sp_atualizar_status` | 300 ms |
| `vw_vendas_por_categoria` | 2 s |
| `sp_relatorio_vendas` (período de 30 dias) | 3 s |
| Espera máxima por bloqueio de linha | 10 s (`innodb_lock_wait_timeout`) |

Qualquer consulta acima de 1 segundo entra no log de consultas lentas e é analisada pelo DBA.

### 5.4 Atendimento a incidentes

| Severidade | Exemplo | Resposta | Solução (meta) | Horário de atendimento |
|---|---|---|---|---|
| **1 – Crítica** | Banco fora do ar; perda ou corrupção de dados | **15 min** | **4 h** (igual ao RTO) | 24 × 7 |
| **2 – Alta** | Lentidão que afeta as vendas; replicação parada; disco acima de 85% | 1 h | 8 h | Seg a sex, 07h às 22h |
| **3 – Média** | Falha com solução paliativa; relatório com erro | 4 h úteis | 3 dias úteis | Seg a sex, 08h às 18h |
| **4 – Baixa** | Dúvidas, pedidos de acesso, melhorias | 1 dia útil | 10 dias úteis | Seg a sex, 08h às 18h |

Em incidentes de severidade 1, o DBA atualiza os interessados **a cada 30 minutos**, e o relatório pós-incidente é entregue em até 5 dias úteis. Se o incidente envolver dados pessoais, o encarregado é acionado imediatamente (prazo legal na seção 4.7).

### 5.5 Janelas de manutenção

| Tipo | Janela | Duração máxima | Aviso prévio |
|---|---|---|---|
| **Programada** (atualizações, correções de segurança, manutenção de índices) | **Domingos, 03:00 às 05:00** (horário de Brasília) | 2 h | 48 h |
| **Emergencial** (correção de segurança crítica) | Quando necessário | o menor possível | assim que possível |

- As janelas programadas usam, em média, 1 domingo por mês para atualizações do MySQL.
- O backup diário (01:00) termina antes da janela e **não exige parada do serviço**.
- A atualização é feita primeiro na **réplica**; depois, faz-se a troca (promoção) e atualiza-se o antigo primário, o que reduz a indisponibilidade para poucos minutos.

### 5.6 Acompanhamento do SLA

- Relatório **mensal** com: disponibilidade, incidentes por severidade, tempos de resposta, resultado do teste de restauração e ocupação de disco.
- Revisão do SLA, da capacidade e da matriz de acessos a cada **trimestre**.

---

## 6. Status e limitações

| Item | Status |
|---|---|
| Instância MySQL 8.0 e banco `loja_virtual` | **Implementado** (ambiente de desenvolvimento) |
| Scripts versionados no Git | **Implementado** |
| Perfis e permissões (`08_seguranca_roles.sql`) | **Implementado e testado** (seção 4.8) |
| Trigger de auditoria de status | **Implementado** |
| Backup e restore manuais com `mysqldump` | **Implementado e testado** (seção 2.8) |
| Backups automáticos, binlogs e cópia externa | Proposto |
| Réplica, balanceador, rede segmentada | Proposto |
| Monitoramento e alertas | Proposto |
| TLS obrigatório e criptografia em repouso | Proposto |
| Plugin de auditoria | Proposto |
| Cluster (InnoDB Cluster) | Evolução futura |

**Limitações:**
- As **estimativas de capacidade** dependem das premissas da seção 3.1. Com dados reais, os números mudam.
- Os **IPs, nomes de servidores e prazos de SLA** são propostas de referência, não compromissos contratados.
- Não existe uma aplicação: o acesso ao banco é só por SQL. As regras de privacidade que dependem da aplicação (aviso de privacidade, coleta de consentimento) ficam fora do escopo deste banco.
- O texto sobre LGPD/GDPR é técnico e **não é aconselhamento jurídico**.

**Documentos relacionados:** [modelo conceitual](modelo_conceitual.md), [modelo lógico](modelo_logico.md), [modelo físico](modelo_fisico.md), [regras de negócio](regras_de_negocio.md), [objetos programáveis](objetos_programaveis.md).
