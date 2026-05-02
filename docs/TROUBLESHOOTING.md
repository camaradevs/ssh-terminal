# Troubleshooting

## Diagnóstico rápido

```bash
sudo /opt/ttyd-mobile/bin/status.sh
```

Mostra estado dos dois serviços, URL atual, porta 7681 e últimas linhas do log.

## Tabela de sintomas comuns

| Sintoma | Causa provável | Solução |
|---|---|---|
| `502 Bad Gateway` da Cloudflare | ttyd parado | `sudo systemctl restart ttyd` |
| `530` da Cloudflare | cloudflared não consegue acessar `127.0.0.1:7681` | Verifique `sudo ss -ltn` mostra `7681`. Veja logs do ttyd. |
| Página carrega, terminal preto | WebSocket bloqueado / handshake falha | Confirme HTTPS. Abra DevTools no Safari iOS (Mac → Develop → iPhone → Console) e veja erros. |
| "Não consigo digitar" | Faltou `--writable` no ttyd | A unit já tem; reinstale: `sudo bash install.sh --skip-deps` |
| Senha pedida toda hora | Safari não persiste basic auth | Adicione à Tela Inicial e use o PWA standalone — funciona melhor que aba normal. |
| Botões da toolbar não fazem nada | xterm.js sem foco | Toque rapidamente no terminal antes do botão. Já tentamos `term.focus()` mas iOS às vezes ignora. |
| Setas mostram letras estranhas (`OA`, `OB`) | Programa em "application cursor mode" (htop/mc) | Aba Extra → toque em "cursor: normal" para alternar |
| Conexão cai ao bloquear iPhone | Esperado (iOS suspende WS) | tmux preserva sessão. Reabra → reanexa. Toque "recarregar" se necessário. |
| Performance lenta no scroll | iPhone antigo sem WebGL | Force canvas: edite `index.html` e adicione `rendererType: 'canvas'` no `new Terminal()` |
| URL trycloudflare muda toda vez | Característica do Quick Tunnel | Use `show-url.sh` ou migre para Named Tunnel (URL fixa) |
| F11/Cmd+W fecha o Safari em vez de mandar tecla | Browser intercepta | PWA standalone reduz isso. F-keys via toolbar funcionam. |
| `apt install cloudflared` falha com erro multi-arch | Lista APT sem `arch=amd64` | Edite `/etc/apt/sources.list.d/cloudflared.list` adicionando `[arch=amd64 signed-by=...]` |
| `journalctl -u ttyd` mostra "address already in use" | Outro processo na 7681 | `sudo lsof -i :7681 -P` e mate / mude porta |
| `qrencode: command not found` | Pacote não instalado | `sudo apt install qrencode` (não-crítico) |
| Toolbar não aparece (só terminal) | jsDelivr CDN bloqueado pela rede | Veja "CDN bloqueado" abaixo |

## Como abrir Web Inspector no Safari do iPhone

Para ver erros JS / WebSocket reais:

1. iPhone: Ajustes → Safari → Avançado → **Inspetor da Web** ON.
2. Conecte o iPhone via USB ao Mac.
3. Mac Safari: Ajustes → Avançado → **Mostrar menu Desenvolver**.
4. Mac Safari → menu Desenvolver → seu iPhone → escolha a aba do terminal.
5. Console / Network mostra tudo, incluindo frames WebSocket.

Sem Mac: use o **Eruda** injetado no `index.html` (não habilitado por default; veja
seção "Console no próprio iPhone" abaixo).

## Console no próprio iPhone (sem Mac)

Adicione no `<head>` do `www/index.html` durante debug:

```html
<script src="//cdn.jsdelivr.net/npm/eruda"></script>
<script>eruda.init();</script>
```

Recarregue a página no iPhone — um botão flutuante aparece no canto, com console
JS, network, etc. **Remova após debug** — vaza dados.

## CDN bloqueado / sem Internet externa após boot do tunnel

Se sua rede bloqueia `cdn.jsdelivr.net`, o `index.html` não carrega xterm.js e a
página fica em branco/sem terminal.

**Opção 1 — usar outra CDN.** Edite `/opt/ttyd-mobile/www/index.html`:

```bash
sudo sed -i 's|cdn.jsdelivr.net/npm/@xterm|unpkg.com/@xterm|g' \
  /opt/ttyd-mobile/www/index.html
sudo systemctl restart ttyd
```

**Opção 2 — embed inline.** Baixe os 3 JS e o CSS, base64-encode e inline.
Trabalhoso mas elimina a dependência de Internet:

```bash
cd /tmp
curl -fLO https://cdn.jsdelivr.net/npm/@xterm/xterm@5.5.0/lib/xterm.min.js
curl -fLO https://cdn.jsdelivr.net/npm/@xterm/xterm@5.5.0/css/xterm.min.css
curl -fLO https://cdn.jsdelivr.net/npm/@xterm/addon-fit@0.10.0/lib/addon-fit.min.js
curl -fLO https://cdn.jsdelivr.net/npm/@xterm/addon-web-links@0.11.0/lib/addon-web-links.min.js
# Substitua manualmente as <script src=...> e <link rel=stylesheet> por blocos inline.
```

**Opção 3 — proxy reverso.** Coloque um Caddy/nginx na frente do ttyd, sirva
`www/` localmente. Sai do escopo do Quick Tunnel mínimo, mas remove a CDN.

## Permissão de clipboard no Safari

O botão "Paste" usa `navigator.clipboard.readText()`. Safari iOS exige:

1. HTTPS (já temos via Cloudflare).
2. Gesto explícito do usuário (o toque já é).
3. Permissão concedida no primeiro uso (popup do iOS).

Se o paste não funciona, tente com PWA standalone (algumas APIs Safari só liberam
ali) e confirme em Ajustes → Safari → seguir tudo.

## Erro "tmux: server failed to start"

Geralmente significa que `/tmp` está quase cheio ou não permite criar sockets.
Verifique:

```bash
df -h /tmp
ls -la /tmp/tmux-*
```

Se necessário:

```bash
sudo rm -rf /tmp/tmux-$(id -u)
sudo systemctl restart ttyd
```

## Recuperar acesso quando perdeu a senha

```bash
# Gera nova senha e reinicia
sudo openssl rand -base64 24 | tr -d '/+= \n' | head -c 24 | \
  xargs -I{} sudo bash -c 'echo "TTYD_CREDS=admin:{}" > /etc/ttyd-mobile/credentials'
sudo chmod 0640 /etc/ttyd-mobile/credentials
sudo chown root:$USER /etc/ttyd-mobile/credentials
sudo systemctl restart ttyd

# Mostra a nova
sudo cat /etc/ttyd-mobile/credentials
```

## URL não aparece em `/var/lib/ttyd-mobile/url.txt`

```bash
# 1. cloudflared rodando?
systemctl status cloudflared-quick
# 2. Ver log inteiro do tunnel
sudo tail -200 /var/log/cloudflared-quick.log
# 3. Captura manual para descartar problema do wrapper:
sudo systemctl stop cloudflared-quick
cloudflared tunnel --url http://127.0.0.1:7681
# se URL aparece aqui, o wrapper tem problema; reinstale ele:
sudo cp bin/quick-tunnel.sh /opt/ttyd-mobile/bin/
sudo systemctl start cloudflared-quick
```
