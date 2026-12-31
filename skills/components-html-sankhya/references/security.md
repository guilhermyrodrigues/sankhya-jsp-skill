# Segurança: identidade, permissão, escape e escrita

Regras que valem para os dois padrões (Gadget/Dashboard e Standalone). Os templates em `assets/`
já seguem tudo o que está aqui; ao gerar código novo, não regrida nenhum item.

---

## 1. Identidade do usuário — sempre da sessão

O usuário vem **somente** da sessão autenticada do Workspace, lida por reflection (importar a classe
do objeto de sessão costuma causar erro de compilação no JSP):

```jsp
<%
    /* null/-1 = não identificado. 0 = SUP, usuário válido (enxerga tudo). */
    String codUsuLogado = "-1";
    Object usuarioLogadoObj = session.getAttribute("usuarioLogado");
    if (usuarioLogadoObj != null) {
        try {
            java.lang.reflect.Method metodoId = usuarioLogadoObj.getClass().getMethod("getUserID");
            metodoId.setAccessible(true);
            Object id = metodoId.invoke(usuarioLogadoObj);
            String texto = id == null ? "" : id.toString().trim();
            if (texto.matches("^[0-9]{1,10}$")) codUsuLogado = texto;
        } catch (Exception e) {
            codUsuLogado = "-1";
        }
    }
    pageContext.setAttribute("codUsuLogado", codUsuLogado);
%>
```

Regras:

- **Nunca** aceite o usuário de parâmetro da URL ou do POST (`?codUsu=`, `codUsuUrl`, campo oculto).
  Qualquer pessoa troca o número e passa a ver os dados de outro usuário; se o valor for concatenado
  no SQL, vira também injeção de SQL.
- **Fallback de falha = -1** (ou `null` no Standalone), nunca `"0"`: `0` é o SUP, que enxerga tudo.
- Trate `0` como usuário válido (o SUP existe e usa as telas).
- Valide como numérico antes de usar (`^[0-9]+$`), mesmo vindo da sessão.
- Usuário não identificado: mostre o aviso "Usuário não identificado" na tela e, no Standalone,
  recuse toda action com erro JSON.
- Nome e e-mail, quando necessários, saem de `TSIUSU` pelo `CODUSU` da sessão.

### `STP_GET_CODUSULOGADO` não identifica o usuário no JSP

`STP_GET_CODUSULOGADO` (função nativa) só devolve a variável de pacote
`TSIUSU_LOG_PKG.V_CODUSULOG`, que vale **por sessão de banco**. A conexão usada pelo JSP
(`<snk:query>` ou `JdbcWrapper`) vem de um pool e normalmente traz `0` — o SUP. Usar essa função
num filtro de permissão pode mostrar **tudo** para qualquer usuário. Não use em filtros. (Para
gravar, veja a seção 6.)

### Gadget com parâmetro `CODUSU` invisível (legado)

Componentes antigos recebiam o usuário por um parâmetro invisível `CODUSU` no XML e o repassavam
na URL a cada recarga. Isso não é mais necessário: a sessão está disponível no JSP, inclusive nas
recargas. Ao converter um componente legado, remova o repasse pela URL e leia o usuário da sessão.

---

## 2. Permissão — sempre no servidor

**Toda query de dados restritos filtra por permissão no servidor, com o usuário da sessão.**

- No Gadget, o filtro fica no SQL do `<snk:query>` (executado no servidor) usando `${codUsuLogado}`
  — que só contém dígitos ou `-1`, porque foi validado no scriptlet.
- No Standalone, o filtro fica no SQL da action, com o usuário em bind (`?`).
- `executeQuery()` (API JavaScript) envia o SQL **a partir do navegador**: o usuário pode abrir o
  console e mudar a query. Filtro de permissão escrito no JS não protege nada. Use `executeQuery`
  apenas para dados que qualquer usuário da tela pode ver; dados restritos vêm de `<snk:query>` ou
  de uma action do próprio JSP.
- Filtros visuais (dropdown de empresa, CR...) **restringem dentro** do que a permissão liberou;
  nunca são a permissão.

### Modelo de permissão: adapte ao da sua empresa

O Sankhya não tem uma função padrão única de "empresas permitidas para o usuário" que sirva a
qualquer componente. Cada empresa resolve isso de um jeito (tabela própria, regra por grupo,
vendedor vinculado, CR do responsável...). Os templates trazem um **placeholder intencional**, que
quebra a query até ser trocado:

```sql
AND CAB.CODEMP IN (SELECT P.CODEMP FROM <SUA_TABELA_PERMISSAO> P WHERE P.CODUSU = ${codUsuLogado})
```

Exemplos de como adaptar (escolha o que existe no seu ambiente). Por grupo de usuário, com uma
tabela própria que liga grupo a empresa:

```sql
AND CAB.CODEMP IN (
    SELECT GE.CODEMP
      FROM <SUA_TABELA_GRUPO_EMPRESA> GE
      JOIN TSIUSU U ON U.CODGRUPO = GE.CODGRUPO
     WHERE U.CODUSU = ${codUsuLogado}
       AND (U.DTLIMACESSO IS NULL OR U.DTLIMACESSO >= TRUNC(SYSDATE)))
```

Por vendedor vinculado ao usuário (campo nativo `TSIUSU.CODVEND`):

```sql
AND CAB.CODVEND = (SELECT U.CODVEND FROM TSIUSU U WHERE U.CODUSU = ${codUsuLogado})
```

(Os exemplos não têm comentários dentro do SQL de propósito: o `<snk:query>` não os aceita bem —
ver `pitfalls-and-architecture.md`.)

> Se a sua empresa tem uma função própria de permissão, use-a passando o usuário da sessão como
> argumento — nunca deixe o argumento cair no padrão `STP_GET_CODUSULOGADO` (seção 1).

Mantenha a mesma regra em **todas** as queries da tela (dados, listas de filtro, totalizadores).

---

## 3. Parâmetros que entram no SQL

`<snk:query>` **interpola texto**: `${dtIni}` vira parte do SQL. Todo valor do request que entra
ali é validado no scriptlet antes; valor inválido cai no padrão.

| Tipo | Validação | Padrão |
|---|---|---|
| Data | regex `^[12][0-9]{3}-[01][0-9]-[0-3][0-9]$` + `SimpleDateFormat("yyyy-MM-dd")` com `setLenient(false)` | calculado (ex.: 1º dia do mês atual, hoje) — nunca uma data fixa |
| Número/código | regex `^[0-9]{1,15}$` | vazio = "todos" |
| Lista de códigos | cada item com a regex de número; junte com vírgula | vazio = "todos" |
| Texto livre | **não** interpole no `<snk:query>`; filtre no cliente ou use action com bind | — |
| Valor de lista do dicionário | aceitar só os valores de `TDDOPC` (ver `pitfalls-and-architecture.md`) | — |

Ver o helper `dataOuPadrao` em `assets/jsp-base-template.jsp`.

No Standalone (e em qualquer `JdbcWrapper`), **todo valor do request entra por bind `?`**. Só
concatene no SQL constantes do código ou itens de uma lista fixa (ex.: nome de coluna escolhido
de um `switch`).

---

## 4. Escape de saída

O servidor escreve HTML e JavaScript. Cada contexto tem o seu escape.

### 4.1 String JavaScript gerada pelo JSP (Gadget) — helper `js`

A antiga "cadeia REPLACE tripla" no SQL (`REPLACE(REPLACE(REPLACE(c, CHR(13)...), '''', '')`) não
é mais a regra: ela apaga apóstrofos do dado ("D'Ávila" vira "DÁvila") e não trata `\`,
`</script>`, U+2028/U+2029 nem XSS.

Use o helper `js` (já no template): um `java.util.AbstractMap` anônimo publicado em
`pageContext`, cujo `get()` chama `escapeJs`. Ele escapa `\`, aspas simples e duplas, controles
(CR, LF, TAB...), todo caractere fora do ASCII (inclui U+2028/U+2029) e `<`, `>`, `&` como escape
unicode do JavaScript. A saída é ASCII puro: não quebra o script, não fecha a tag `<script>` e não
sofre com o ISO-8859-1 da página.

```jsp
var DADOS = [
    <c:forEach var="row" items="${qDados.rows}" varStatus="st">
    { id: ${empty row.ID ? 0 : row.ID}, nome: '${js[row.NOME]}' }<c:if test="${!st.last}">,</c:if>
    </c:forEach>
];
```

O valor chega ao JS como **texto puro** (sem entidades HTML) — por isso não precisa de
`decodeHtml` no navegador, mas **precisa** de `escapeHtml` ao ir para `innerHTML` (4.3).

### 4.2 JSON das actions (Standalone) — `jsonStr`/`escapeJson`

JSON sempre montado com `jsonStr(...)` (strings) e `jsonNum(...)` (números `BigDecimal`). O
`escapeJson` do template escapa `\`, `"`, controles, não-ASCII (U+2028/U+2029 incluídos) e `<` como
`\u003c`. Nunca concatene `"\"" + valor + "\""`.

### 4.3 HTML montado no navegador — `escapeHtml`

Toda concatenação que vai para `innerHTML`, `$(...).html()`, `render` do DataTables ou tooltip do
ECharts passa por `escapeHtml` (escapa `& < > " '`). No DataTables, prefira
`render: $.fn.dataTable.render.text()` para colunas de texto. Para criar elementos com texto, prefira
`document.createElement` + `textContent`/`createTextNode`.

### 4.4 HTML gerado no servidor

`<c:out value="${row.NOME}"/>` ou `${fn:escapeXml(row.NOME)}` em todo texto e atributo HTML vindo
do banco ou do request (taglib `fn`: `http://java.sun.com/jsp/jstl/functions`). No scriptlet,
`escapeHtml(...)` antes de `out.print`.

### 4.5 Eventos — nada de `onclick="f('texto')"`

Texto dentro de atributo de evento passa por dois parsers (HTML e JS) e é a forma mais comum de
XSS. Use `data-*` e um listener delegado:

```javascript
/* HTML: <button type="button" data-acao="abrir" data-id="123">Abrir</button> */
document.addEventListener('click', function (ev) {
    var btn = ev.target.closest('[data-acao="abrir"]');
    if (btn) abrirRegistro(Number(btn.getAttribute('data-id')));
});
```

---

## 5. Escrita no banco

1. **Bind em tudo** o que vem do request (`?`).
2. **Só POST** para actions de escrita.
3. **Permissão conferida no servidor**: o `id` veio do cliente. Antes de gravar, confirme que o
   registro existe e que o usuário da sessão pode alterá-lo (dono, responsável, grupo...).
4. **Várias etapas → um único bloco PL/SQL** `BEGIN ...; ...; END;`. O bloco é atômico: se um
   gatilho barrar uma etapa, nada fica pela metade. Nada de statements soltos em sequência.
5. **Transição de estado condicionada** no próprio `UPDATE` (ex.: `AND DHAPROV IS NULL`,
   `AND STATUS = 'P'`) e confira que **exatamente 1** linha foi afetada:
   - statement único: `if (ps.executeUpdate() != 1) → erro "registro já alterado"`;
   - dentro do bloco: `IF SQL%ROWCOUNT <> 1 THEN RAISE_APPLICATION_ERROR(-20001, '...'); END IF;`.
   Isso cobre duplo clique, duas abas e concorrência (otimista).
6. **Nada de `catch {}` vazio**: erro de escrita volta para a tela (limpo, seção 7) e o detalhe
   técnico vai para o log.
7. **Limites em bytes**: colunas `VARCHAR2(n BYTE)` contam bytes; em banco UTF-8 cada acento
   ocupa 2. Use `SUBSTRB(?, 1, n)` ou recuse o texto acima do limite com mensagem clara (cortar
   calado perde dados).
8. No navegador, **desabilite o botão** durante a chamada (não substitui o item 5).

Exemplo completo: `acaoAprovarRegistro` em `assets/standalone-app-base-template.jsp`.

### Chaves

- Prefira a numeração nativa do Sankhya para a tabela ou uma `SEQUENCE`.
- Se precisar de `MAX+1` (numeração que reinicia por contexto), trate a colisão com retry em
  `ORA-00001` — ver `standalone-app-architecture.md`.

### Tabela filha (ORA-02291)

Ao inserir em tabela filha, garanta o registro mãe antes (`MERGE INTO` na mãe), no mesmo bloco
PL/SQL.

---

## 6. Usuário para os gatilhos (triggers)

Os gatilhos nativos e customizados identificam quem gravou por `STP_GET_CODUSULOGADO`. Na conexão
do JSP essa variável costuma valer `0`; sem ajuste, toda gravação sai como SUP (auditoria errada e
regras de gatilho aplicadas ao usuário errado).

Antes de gravar, defina o usuário da sessão; **no `finally`, restaure o valor anterior** — a
conexão volta para um pool compartilhado e o próximo uso herdaria o seu usuário.

```java
/* definirUsuarioBanco / restaurarUsuarioBanco: ver standalone-app-base-template.jsp */
BigDecimal anterior = null;
boolean definido = false;
try {
    anterior = definirUsuarioBanco(stmts, jdbc, codUsuLogado); /* lê o atual e grava o novo */
    definido = true;
    /* ... bloco de escrita ... */
} finally {
    if (definido) restaurarUsuarioBanco(stmts, jdbc, anterior);
    fecharSessao(stmts, jdbc);
}
```

Duas formas de definir (ambas existem no Sankhya padrão; confira na sua versão):

| Forma | O que faz |
|---|---|
| `BEGIN TSIUSU_LOG_PKG.V_CODUSULOG := ?; END;` | Só troca a variável lida por `STP_GET_CODUSULOGADO`. Leve e fácil de restaurar. **Recomendada.** |
| `BEGIN STP_SET_CODUSULOGADO(?); END;` | Procedure nativa: além da variável, preenche `TSIUSU_LOG_PKG.V_NOMEUSULOG`, recarrega variáveis de sistema e reativa gatilhos desativados. Falha se o usuário não existir em `TSIUSU`. Use se os seus gatilhos dependem do nome do usuário. |

### `STP_SET_ATUALIZANDO`

`STP_SET_ATUALIZANDO('S')` liga uma variável que muitos gatilhos usam para **pular validações**.
Só use se souber exatamente quais validações está pulando, e restaure no `finally`. Como
`STP_GET_ATUALIZANDO` devolve `BOOLEAN` (não dá para ler num `SELECT`), guarde o valor anterior
num bloco PL/SQL:

```java
java.sql.Connection conn = (java.sql.Connection) jdbc.getClass().getMethod("getConnection").invoke(jdbc);
java.sql.CallableStatement cs = conn.prepareCall(
    "DECLARE V VARCHAR2(1) := 'N'; BEGIN IF STP_GET_ATUALIZANDO THEN V := 'S'; END IF; "
    + "? := V; STP_SET_ATUALIZANDO('S'); END;");
stmts.add(cs);
cs.registerOutParameter(1, java.sql.Types.VARCHAR);
cs.execute();
String atualizandoAnterior = cs.getString(1);
/* no finally: BEGIN STP_SET_ATUALIZANDO(?); END; com atualizandoAnterior */
```

---

## 7. Mensagens de erro

- Mensagens de `RAISE_APPLICATION_ERROR` (ORA-20xxx) costumam chegar com HTML, códigos `ORA-` e a
  pilha (`ORA-06512`). Limpe antes de mostrar — helper `limparMensagemErro` no template Standalone.
- Erros técnicos (tabela inexistente, conversão, rede) **não** vão para a tela: mostre uma mensagem
  padrão e registre o detalhe no log do servidor.
- Nunca devolva `e.toString()`, stack trace ou SQL para o navegador.

---

## 8. Arquivos

### Download — `SessionFile`

Para entregar um arquivo gerado ou lido do banco, o padrão usado em produção é publicar um
`com.sankhya.util.SessionFile` na sessão e abrir o visualizador nativo (classe e URL internas do
Sankhya — verifique se existem na sua versão):

```java
String chave = java.util.UUID.randomUUID().toString();
com.sankhya.util.SessionFile sf = com.sankhya.util.SessionFile.createSessionFile(nomeArquivo, mimeType, bytes);
session.setAttribute(chave, sf);
out.print("{\"ok\":true,\"url\":" + jsonStr("/mge/visualizadorArquivos.mge?chaveArquivo=" + chave) + "}");
```

- Confira a permissão do usuário sobre o arquivo **antes** de publicá-lo.
- O atributo fica na sessão até ser removido: guarde as chaves geradas e remova as antigas
  (`session.removeAttribute(chave)`) na próxima geração ou numa action de limpeza, para não
  acumular arquivos em memória.
- Nome do arquivo vindo do banco: remova `/`, `\` e caracteres de controle.

### Upload

- Valide no **servidor**: tamanho máximo (antes de ler tudo para a memória) e tipo real pelos
  *magic bytes* (PNG `89 50 4E 47`, JPEG `FF D8`, PDF `25 50 44 46`), não pela extensão nem pelo
  `Content-Type` enviado pelo navegador.
- Confira a permissão sobre o registro ao qual o arquivo será anexado.
