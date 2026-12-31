# API JavaScript nativa do Sankhya Workspace

Funções disponíveis em componentes HTML5 (JSP) abertos dentro do Workspace. Ficam globais depois
que `<snk:load/>` é carregado no `<head>`. Fora do Workspace (arquivo aberto direto no navegador)
elas não existem — sempre teste com `typeof fn === 'function'`.

| Função | Para quê |
|---|---|
| `executeQuery(sql, params, onSuccess, onError)` | Executar um SELECT a partir do JavaScript |
| `openApp(resourceID, params)` | Abrir outra tela do Workspace |
| `openLevel(nivel, params)` | Abrir outro nível do mesmo dashboard |
| `refreshDetails(componentID, params)` | Atualizar um componente de detalhe do dashboard |
| `openPage(url, params)` | Abrir página externa ao Workspace |

---

## `executeQuery(query, parameters, onSuccess, onError)`

Executa um SELECT com parâmetros tipados e devolve, no `onSuccess`, uma **string** JSON:
`[{"COL1":"VALOR","COL2":"VALOR"}, ...]`.

> **Segurança:** o SQL é montado no navegador e pode ser alterado pelo usuário no console.
> Filtro de permissão escrito aqui não protege nada. Use `executeQuery` só para dados que qualquer
> usuário da tela pode ver; dados restritos vêm de `<snk:query>` ou de uma action do próprio JSP
> (`security.md` §2).

```javascript
var sql = "SELECT CODPARC, NOMEPARC FROM TGFPAR WHERE CODPARC = ?";
var params = [{ value: codParc, type: 'I' }];

carregando(true);
executeQuery(sql, params, function (valor) {
    try {
        var linhas = JSON.parse(valor);
        renderizar(linhas);
    } finally {
        carregando(false);
    }
}, function (erro) {
    carregando(false);
    console.error(erro);
    document.getElementById('msg').textContent = 'Erro ao carregar dados.';
});
```

- Valores sempre por `?` no array de parâmetros, nunca concatenados na string SQL.
- Sem comentários dentro do SQL.
- Overlay de loading em toda chamada (`pitfalls-and-architecture.md` §3).
- Várias chamadas seguidas (ex.: digitação): use token de sequência para descartar respostas
  antigas (`standalone-app-architecture.md` §6).

### Tipos de parâmetro

| Tipo do parâmetro no XML | `type` | Exemplo |
|---|---|---|
| Data / Data e hora | `"D"` | `{ value: '${js[DTREF]}', type: 'D' }` |
| Período (início/fim) | `"D"` | `{ value: '${js[PERIODO.INI]}', type: 'D' }` |
| Entidade/Tabela (código) | `"I"` | `{ value: '${js[CODPARC]}', type: 'I' }` |
| `singleList:Text` | `"I"` | `{ value: '${js[SITUACAO]}', type: 'I' }` |
| `multiList:Text` | `"IN"` | `{ value: '${js[EMPRESAS]}', type: 'IN' }` com `WHERE CODEMP IN (?)` |
| Texto | `"S"` | `{ value: '${js[RAZAO]}', type: 'S' }` |

Mesmo para parâmetros do XML, use o helper `js` ao escrever o valor dentro de string JS.

### Montagem condicional

```javascript
var sql = "SELECT CODPARC, NOMEPARC FROM TGFPAR WHERE CODPARC IN (?)";
var params = [{ value: '${js[PARCEIROS]}', type: 'IN' }];

if ('${js[DTALTER]}' !== '') {
    sql += " AND DTALTER >= ?";
    params.push({ value: '${js[DTALTER]}', type: 'D' });
}
if ('${js[SITUACAO]}' !== '' && '${js[SITUACAO]}' !== '0') {
    sql += " AND ATIVO = ?";
    params.push({ value: '${js[SITUACAO]}', type: 'S' });
}
sql += " ORDER BY CODPARC";
```

- `multiList:Text` sem nenhum item marcado envia **todos** os valores; em uso fixo na query, trate-o
  como obrigatório e primeiro do array.
- `singleList:Text` chega vazio quando não tem opções configuradas e `"0"` quando tem opções mas
  nenhuma foi escolhida.

---

## `openApp(resourceID, params)`

Abre outra tela do Workspace, opcionalmente filtrada pela chave.

```javascript
function abrirTela(resourceId, params) {
    if (typeof openApp !== 'function') { console.warn('openApp indisponivel fora do Workspace.'); return; }
    try { openApp(resourceId, params); } catch (e) { console.warn('Falha ao abrir tela.', e); }
}

/* Cadastro de Parceiros */
abrirTela('br.com.sankhya.core.cad.parceiros', { CODPARC: Number(codParc) });
```

- `resourceID` de telas nativas segue o padrão `br.com.sankhya.<modulo>...` (ex.:
  `br.com.sankhya.core.cad.parceiros`, `br.com.sankhya.com.mov.CentralNotas`,
  `br.com.sankhya.fin.cad.movimentacaoFinanceira`). Telas adicionais (personalizadas) usam
  `br.com.sankhya.menu.adicional.<NOME_DA_INSTANCIA>`. Confirme o ID na sua versão antes de usar
  — por exemplo, abrindo a tela e conferindo o identificador do recurso.
- Os parâmetros são os campos da chave da tela (ex.: `CODPARC`, `NUNOTA`). Teste se a tela de
  destino aplica o filtro: algumas telas antigas (versão Flex) abrem sem carregar o registro.
- Nunca use links ou `window.open` para telas do ERP (`pitfalls-and-architecture.md` A9).
- Disparo a partir de tabela/lista: `data-*` + listener delegado (`security.md` §4.5).

---

## `openLevel(nivel, params)`

Abre outro nível do mesmo dashboard (definido no XML em `<level>`).

```javascript
openLevel('lvl_detalhe', { CODEMP: 1, NUNOTA: 12345 });
```

## `refreshDetails(componentID, params)`

Atualiza um componente de detalhe do mesmo dashboard.

```javascript
refreshDetails('html5_detalhe', { CODPARC: Number(codParc) });
```

## `openPage(url, params)`

Abre uma página externa ao Workspace.

```javascript
openPage('https://exemplo.com.br/relatorio', { ID: 123 });
```

---

## Parâmetros do XML → JSP

Cada `<parameter>` do XML vira uma variável EL no JSP:

```xml
<parameter id="DTREF"    description="Data"     metadata="Date" .../>
<parameter id="EMPRESAS" description="Empresas" metadata="multiList:Text" .../>
<parameter id="PERIODO"  description="Período"  metadata="Period" .../>
```

```jsp
${DTREF}          <%-- data --%>
${EMPRESAS}       <%-- multiList: valores separados por vírgula --%>
${PERIODO.INI}    <%-- início do período --%>
${PERIODO.FIN}    <%-- fim do período --%>
```

São texto vindo de fora: valide antes de interpolar no `<snk:query>` (`jsp-patterns.md` §3) e use
`${js[...]}` ao escrever em string JS.

> Componentes antigos tinham um parâmetro invisível `CODUSU` para identificar o usuário. Ele não é
> mais necessário — o usuário vem da sessão (`security.md` §1).

---

## Tabela dinâmica a partir do `executeQuery`

Monte células com `textContent` (nunca `innerHTML` com dado) e ações com `data-*`:

```javascript
function montarTabela(tabela, linhas) {
    tabela.innerHTML = '';
    if (!linhas.length) return;
    var colunas = Object.keys(linhas[0]);

    var cab = tabela.createTHead().insertRow(0);
    colunas.forEach(function (c) {
        var th = document.createElement('th');
        th.textContent = c;
        cab.appendChild(th);
    });

    var corpo = tabela.createTBody();
    linhas.forEach(function (l) {
        var tr = corpo.insertRow(-1);
        colunas.forEach(function (c) { tr.insertCell(-1).textContent = l[c] == null ? '' : l[c]; });
        var btn = document.createElement('button');
        btn.type = 'button';
        btn.className = 'btn btn-sm btn-outline-primary';
        btn.textContent = 'Abrir';
        btn.setAttribute('data-acao', 'abrir-parceiro');
        btn.setAttribute('data-codparc', l.CODPARC);
        tr.insertCell(-1).appendChild(btn);
    });
}

document.addEventListener('click', function (ev) {
    var btn = ev.target.closest('[data-acao="abrir-parceiro"]');
    if (btn) abrirTela('br.com.sankhya.core.cad.parceiros', { CODPARC: Number(btn.getAttribute('data-codparc')) });
});
```
