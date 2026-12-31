# Armadilhas da plataforma e arquitetura

Problemas reais de componentes HTML5/JSP no Sankhya Workspace e como evitá-los. Segurança
(identidade, permissão, escape, escrita) está em `security.md`; aqui ficam as armadilhas de
plataforma, banco e navegador.

---

## 1. Ciclo de vida: servidor → navegador

```
SERVIDOR (Java/JSP)                     NAVEGADOR
<% scriptlets %>   -> executa Java      recebe HTML pronto
<snk:query>        -> executa SQL       interpreta o JavaScript
<c:forEach>        -> gera texto        ECharts / DataTables desenham
${variavel}        -> EL substituída    openApp() disponível
<snk:load/>        -> injeta a API
        TUDO ISSO ANTES                 SÓ DEPOIS DO SERVIDOR ENTREGAR
```

O servidor **escreve** o JavaScript que o navegador vai rodar. Um dado mal escapado no meio de uma
string JS gera código inválido e a tela inteira fica em branco (`Unexpected end of input`,
`Invalid or unexpected token`).

---

## 2. Armadilhas

### A1 — Volume grande via `<c:forEach>`

Injetar milhares de linhas num array JS com `<c:forEach>` deixa a abertura lenta e pode travar o
navegador.

- Até alguns milhares de linhas compactas: `<snk:query>` + array JS é aceitável.
- Acima disso: agregue no SQL (a tela quase nunca precisa de cada linha) ou sirva os dados por uma
  action JSON paginada do próprio JSP (padrão Standalone, que também funciona dentro de um Gadget).
- `executeQuery()` só para dados **não restritos** (o SQL sai do navegador — `security.md` §2).

### A2 — Texto do banco dentro de string JS

ENTER, aspas, `\` ou `</script>` num campo de texto quebram o script. Use o helper `js`
(`'${js[row.CAMPO]}'`) — `security.md` §4.1. Não use mais a cadeia `REPLACE` no SQL.

### A3 — Tags JSP/JSTL dentro de comentários ou strings JS

O JSP é processado **antes** de virar JS: `<c:forEach>` num comentário JS é executado; `<snk:load/>`
numa string é substituído. Nunca escreva tags JSP/JSTL dentro de comentários ou strings JS — use
texto simples ("tag de carga", "laço do servidor").

### A4 — Valor nulo solto no JS

`{ valor: ${row.VALOR} }` com `NULL` vira `{ valor: }` (erro de sintaxe). Use `NVL(CAMPO, 0)` no
SQL **e** `${empty row.X ? 0 : row.X}` no JSP.

### A5 — Posição do `<snk:load/>`

Uma regra só: **dentro do `<head>`, depois de todos os CDNs (CSS e JS) e antes do `<style>` e das
`<snk:query>`**. Fora do `<head>` ou antes dos CDNs, a página pode abrir em branco sem mensagem.

```html
<head>
    <link ...>                 <!-- 1. CDNs de CSS -->
    <script src="..."></script><!-- 2. CDNs de JS -->
    <snk:load/>                <!-- 3. API do Workspace -->
    <style>...</style>         <!-- 4. CSS próprio -->
    <snk:query ...>            <!-- 5. Queries -->
</head>
```

### A6 — `${...}` dentro de JavaScript é EL do servidor

Com `isELIgnored="false"`, **todo** `${...}` do arquivo é avaliado pelo JSP no servidor — inclusive
dentro de template literals JS. `` `Total: ${total}` `` vira `` `Total: ` `` (a variável EL `total`
não existe) e o erro é silencioso.

- Prefira concatenação: `'Total: ' + total`.
- Se precisar de template literal, escape: `` `Total: \${total}` `` (o JSP entrega `${total}` ao JS).
- `${...}` intencional (EL) dentro de JS só para valores já validados/escapados (`${js[...]}`,
  números com `empty`).

### A7 — Encoding: a página sai em ISO-8859-1

O Sankhya entrega a página como ISO-8859-1: caractere fora do Latin-1 escrito no fonte (→, —, ✓,
emoji, aspas curvas) chega ao navegador como `?`.

- Fonte do JSP **somente com caracteres Latin-1** (acentos do português são Latin-1).
- Fora do Latin-1: entidade HTML (`&rarr;`, `&mdash;`) no HTML, ou `String.fromCharCode(0x2192)` no
  JS. Não escreva `\u2192` dentro de string Java de scriptlet: o compilador Java converte antes e o
  caractere vira `?` na saída.
- Seja coerente: `contentType="text/html; charset=ISO-8859-1"` + `<meta charset="ISO-8859-1">`.
  `pageEncoding` descreve como o **arquivo** está salvo (`UTF-8` nos templates).
- Dados do banco com caracteres fora do Latin-1: o helper `js` e o `escapeJson` já os convertem
  em escape unicode (saída ASCII), então chegam íntegros ao JS.

### A8 — Comentários no SQL do `<snk:query>`

O Sankhya remove os comentários do SQL do `<snk:query>`: hints `/*+ INDEX(...) */` não funcionam, e
um comentário mal fechado ou de linha (`--`) num SQL reformatado pode quebrar a query. **Nada de comentário dentro do SQL** —
comente fora, com `<%-- --%>`.

### A9 — Abrir telas nativas

O componente roda num iframe: links e `window.open` para telas do ERP não funcionam. Use `openApp`
com checagem (`sankhya-native-api.md`):

```javascript
function abrirTela(resourceId, params) {
    if (typeof openApp !== 'function') { console.warn('openApp indisponivel fora do Workspace.'); return; }
    try { openApp(resourceId, params); } catch (e) { console.warn('Falha ao abrir tela.', e); }
}
```

### A10 — URL das chamadas e recargas: `window.location.href`

O Workspace carrega o componente com parâmetros de roteamento na query string. Recarga de página e
AJAX para o próprio JSP usam `window.location.href` (sem o `#hash`), nunca `window.location.pathname`
nem URL relativa fixa — senão toda chamada volta `500` do `html5component.mge`, sem stack trace.

```javascript
var URL_BASE = window.location.href.split('#')[0];   /* correto */
var URL_BASE = window.location.pathname;             /* errado: descarta a query string */
```

Não chame serviços internos do Sankhya por AJAX genérico; para dados use `<snk:query>`,
`executeQuery()` ou uma action do próprio JSP.

**Diagnóstico:** resposta 500 com corpo vazio ("Internal Server Error" genérico) → suspeite da URL
antes do SQL/Java.

### A11 — Formulário com submit real

Um `<form>` que submete de verdade com `action="?"`, `action` relativa ou sem `action` posta para
fora do contexto do Workspace e devolve 500. O problema é o **submit**, não a tag:

- `<form onsubmit="return false">` para agrupar campos (Enter não submete) é ok.
- Envie dados por AJAX (`$.ajax` para `URL_BASE`) ou recarregue com `new URL(window.location.href)`
  + `searchParams.set(...)`.

### A12 — Java em scriptlet

- Prefira comentários `/* ... */`: um `//` vira problema se algum formatador juntar linhas.
- Não quebre uma string SQL com ENTER físico dentro das aspas (`Unclosed string literal` → 500);
  concatene pedaços com `+`.
- Erro de compilação no JSP aparece como 500 genérico; teste em ambiente de homologação.

### A13 — Limite de 64 KB por método Java

O JSP vira uma classe; scriptlets e HTML vão para o método `_jspService`. Arquivos grandes estouram
o limite de 64 KB de bytecode por método (`code too large`) e a página inteira dá 500. Coloque o
roteador e cada action em métodos `static` dentro de `<%! %>` (padrão do
`standalone-app-base-template.jsp`).

### A14 — CLOB na tela (`oracle.sql.CLOB@...`)

CLOB cru aparece como endereço de objeto. Converta no SQL com `DBMS_LOB.SUBSTR(CAMPO, 4000, 1)`
(`TO_CHAR` falha acima de 4000 caracteres) ou leia com `rs.getString` no JDBC.

### A15 — ORA-02291 em tabela filha

Garanta o registro mãe (`MERGE INTO` na tabela mãe) antes do filho, no mesmo bloco PL/SQL.

### A16 — `ROWNUM` com `ORDER BY`

`WHERE ROWNUM <= 10 ORDER BY VALOR DESC` pega 10 linhas quaisquer e **depois** ordena. Use:

```sql
SELECT * FROM (SELECT ... ORDER BY VALOR DESC) WHERE ROWNUM <= 10
```

ou `ORDER BY VALOR DESC FETCH FIRST 10 ROWS ONLY` (Oracle 12c+).

### A17 — Tamanhos e tipos

- `VARCHAR2(n BYTE)`: limite em bytes; em banco UTF-8 cada acento ocupa 2. Use `SUBSTRB`/limite em
  bytes, não `SUBSTR`/`length()`.
- Códigos (`NUNOTA`, `NUFIN`, `CODPARC`...): `BigDecimal` em Java, nunca `int` (passam de 2^31 em
  bases antigas e o erro só aparece em produção).

### A18 — Filtro opcional e plano de execução

`WHERE (? = 'TODOS' OR CODEMP = ?)` é prático, mas em query pesada costuma impedir o uso de índice.
Alternativa: montar o trecho fixo com `?` **só quando o filtro é usado** (ver `acaoListarNotas` no
template Standalone). O SQL continua 100% com bind; só constantes são concatenadas.

### A19 — Campos de lista (rótulos do dicionário)

Campos do tipo lista guardam um código (`'L'`) e o rótulo (`'Liberada'`) fica no dicionário:
`TDDCAM` (campos) + `TDDOPC` (opções). Busque os rótulos de lá em vez de fixar no código, e valide
no servidor que o valor recebido está entre as opções:

```sql
SELECT O.VALOR, O.OPCAO
  FROM TDDOPC O
  JOIN TDDCAM C ON C.NUCAMPO = O.NUCAMPO
 WHERE C.NOMETAB = 'TGFCAB'
   AND C.NOMECAMPO = 'STATUSNOTA'
 ORDER BY O.ORDEM, O.OPCAO
```

### A20 — Statements não fechados

`PreparedStatement`/`ResultSet` sem `close()` vazam cursores e memória no servidor de aplicação.
Registre cada statement numa lista e feche tudo no `finally` (`prepararStmt`/`fecharSessao`), junto
com `JdbcWrapper.closeSession(jdbc)`.

---

## 3. Arquitetura recomendada (Gadget/Dashboard)

```
ABERTURA (rápida)
  scriptlet: usuário da sessão + parâmetros validados + helper js
  <snk:query>: dados já filtrados por permissão (volume pequeno/médio)
  array JS único (fonte de verdade)

NAVEGADOR
  filtros da página -> filtrar() -> fonte filtrada única
       -> KPIs, gráficos, tabela e Excel (todos da mesma fonte)
  período/mês novo  -> recarrega a página (href + searchParams)
  dados pesados     -> action JSON / executeQuery (não restrito) + overlay
```

### Overlay de loading

Para qualquer carga assíncrona (AJAX, `executeQuery`) ou recarga de página:

```html
<style>
    #loadingOverlay { display: none; position: fixed; inset: 0; background: rgba(255,255,255,0.8);
        z-index: 9999; align-items: center; justify-content: center; flex-direction: column; gap: 12px; }
    #loadingOverlay.ativo { display: flex; }
</style>
<div id="loadingOverlay" role="status" aria-live="polite">
    <div class="spinner-border text-primary" style="width:3rem;height:3rem;"></div>
    <span class="fw-bold text-secondary">Carregando dados...</span>
</div>
```

```javascript
function carregando(sim) { document.getElementById('loadingOverlay').classList.toggle('ativo', !!sim); }

carregando(true);
executeQuery(sql, params, function (valor) {
    try { renderizar(JSON.parse(valor)); } finally { carregando(false); }
}, function (erro) {
    carregando(false);
    console.error(erro);
    document.getElementById('msg').textContent = 'Erro ao carregar dados. Tente novamente.';
});
```

### `<snk:query>` × `executeQuery` × action JSON

| Critério | `<snk:query>` | `executeQuery()` | Action JSON do JSP |
|---|---|---|---|
| Onde o SQL roda/é definido | servidor | **navegador** define o SQL | servidor |
| Dados restritos por permissão | ✅ | ❌ (usuário pode alterar o SQL) | ✅ |
| Volume | pequeno/médio | qualquer | qualquer (paginado) |
| Recarregar sem refresh | ❌ | ✅ | ✅ |
| Parâmetros | EL validada no scriptlet | bind tipado (`S`, `I`, `D`, `IN`) | bind `?` |
| Precisa de overlay | não | sim | sim |

---

## 4. Filtros sempre na página

Todos os filtros ficam no painel HTML do componente (`assets/filter-panel-template.jsp`); nenhum
depende da aba de parâmetros nativa do Sankhya.

| Dado | Abordagem |
|---|---|
| Data / período / mês | `input type="date"`/`"month"` + botão que recarrega a página com os novos parâmetros (validados no servidor) |
| Empresa / CR / tipo | dropdown com checkboxes, opções vindas de query já filtrada por permissão; filtragem no cliente |
| Texto livre | input com `debounce` filtrando a fonte única (não `table.search()` isolado) |

Por quê: os filtros nativos recarregam o componente inteiro, o usuário perde o contexto e a
experiência fica dividida entre o ERP e o componente.

---

## 5. Tela em branco — roteiro de diagnóstico

1. Console do navegador (F12): erro de sintaxe JS → dado mal escapado (A2, A4) ou `${}` em template
   literal (A6).
2. "Exibir código-fonte" do iframe: procure onde o script foi cortado ou onde apareceu texto cru.
3. Aviso "Usuário não identificado" → sessão sem `usuarioLogado` (reabra pelo Workspace).
4. 500 sem corpo → URL do AJAX/recarga (A10), submit de formulário (A11), erro de compilação (A12),
   `code too large` (A13).
5. Tela abre sem dados → regra de permissão (`security.md` §2), período sem movimento ou
   placeholder `<SUA_TABELA_PERMISSAO>` ainda no SQL.
