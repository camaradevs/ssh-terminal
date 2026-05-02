# Tutorial: instalação manual passo a passo

> Este documento explica **o que o `install.sh` faz** sob o capô, caso você queira
> entender ou fazer manualmente. Se só quer instalar, use `sudo bash install.sh`
> e volte aqui depois para entender.

## 1. Visão geral da arquitetura

```
[ iPhone Safari ]
       │  HTTPS
       ▼
[ aleatorio.trycloudflare.com ]   ← URL pública gratuita
       │  Cloudflare edge
       ▼
[ cloudflared ]    ← outbound TLS, sem porta aberta no roteador
       │
       ▼ (localhost)
[ ttyd :7681 ]     ← basic auth + index.html customizado
       │
       ▼
[ tmux new -A -s main ]   ← sessão persistente
       │
       ▼
[ bash / vim / htop ]
```

## 2. Pré-requisitos

```bash
sudo apt update && sudo apt full-upgrade -y
sudo apt install -y curl wget git build-essential ca-certificates lsb-release gnupg
lsb_release -a   # esperado: Ubuntu noble (24.04) / Pop!_OS 24.04
```

Crie o diretório de instalação:

```bash
sudo mkdir -p /opt/ttyd-mobile/{www,bin,logs}
sudo chown -R "$USER:$USER" /opt/ttyd-mobile
```

## 3. tmux

```bash
sudo apt install -y tmux
tmux -V                  # esperado: tmux 3.4
```

Copie o `config/tmux.conf` deste repo para `~/.tmux.conf`:

```bash
cp config/tmux.conf ~/.tmux.conf
```

**Por que prefix `C-a`?** O botão "Ctrl+A" da toolbar mobile manda o prefix do tmux
com um único toque. `bind C-a send-prefix` permite mandar literal `C-a` com dois
toques (útil para "início da linha" no bash).

Teste:

```bash
tmux new -s teste
# dentro: C-a c (nova janela), C-a | (split horizontal), C-a d (detach)
tmux ls
tmux kill-session -t teste
```

## 4. ttyd

### 4.1. Via APT (versão 1.7.4 do `noble`)

```bash
sudo apt install -y ttyd
ttyd -v
```

A 1.7.4 já tem `-W`, `-I`, `-t client-option`, suporte a Safari mobile.

### 4.2. (Opcional) Binário oficial 1.7.7

```bash
sudo wget -O /usr/local/bin/ttyd \
  https://github.com/tsl0922/ttyd/releases/download/1.7.7/ttyd.x86_64
sudo chmod +x /usr/local/bin/ttyd
```

> **Crítico:** desde a 1.7.4, ttyd é **read-only por padrão**. Esquecer `-W` é a
> causa #1 de "por que não consigo digitar?".

### 4.3. Teste manual

```bash
ttyd -W -p 7681 -c admin:senhaforte tmux new -A -s main
```

Abra `http://localhost:7681` no Firefox/Chrome do próprio Pop!_OS. Pede login,
joga numa sessão tmux. `Ctrl+C` para parar.

## 5. cloudflared

```bash
# Chave GPG da Cloudflare
sudo install -d -m 0755 /usr/share/keyrings
curl -fsSL https://pkg.cloudflare.com/cloudflare-main.gpg \
  | sudo tee /usr/share/keyrings/cloudflare-main.gpg >/dev/null

# Repositório APT
echo 'deb [arch=amd64 signed-by=/usr/share/keyrings/cloudflare-main.gpg] https://pkg.cloudflare.com/cloudflared noble main' \
  | sudo tee /etc/apt/sources.list.d/cloudflared.list

sudo apt-get update && sudo apt-get install -y cloudflared
cloudflared --version
```

### Teste do Quick Tunnel

```bash
# Em outro terminal, mantenha ttyd rodando
cloudflared tunnel --url http://localhost:7681
```

Saída:

```
+----------------------------------------------------------+
|  Your quick Tunnel has been created! Visit it at:        |
|  https://random-words-1234.trycloudflare.com             |
+----------------------------------------------------------+
```

Abra no Safari do iPhone. Funciona? Pare com Ctrl+C.

## 6. index.html customizado

O arquivo `www/index.html` deste repo:

- Carrega `xterm.js` 5.5.0 via jsDelivr CDN (+ `addon-fit`, `addon-web-links`).
- Implementa o protocolo WebSocket do ttyd manualmente:
  - Subprotocolo `tty`.
  - Cliente → servidor: opcode `0` (input), `1` (resize JSON), `2` (pause), `3` (resume).
  - Servidor → cliente: opcode `0` (output), `1` (title), `2` (prefs JSON).
- Toolbar com 6 abas: Mods, tmux, vim, nano, F-keys, Extra.
- Sticky modifiers (Ctrl/Alt/Shift) que ficam pressionados até a próxima tecla.
- Manifest e `apple-touch-icon` inline via data URI (zero arquivos extras).
- Meta tags `apple-mobile-web-app-*` para PWA standalone.
- `localStorage` persiste tamanho da fonte.
- Detecta visibilitychange para avisar quando WS cai em background.

Copie:

```bash
cp www/index.html /opt/ttyd-mobile/www/index.html
```

## 7. Servir o index.html via `ttyd -I`

Comando manual:

```bash
ttyd -W -p 7681 \
     -c admin:SUA_SENHA \
     -i 127.0.0.1 \
     --max-clients 5 \
     --index /opt/ttyd-mobile/www/index.html \
     -t titleFixed=Terminal \
     -t fontSize=14 \
     -t disableLeaveAlert=true \
     tmux new -A -s main
```

Flags:

| Flag | Efeito |
|---|---|
| `-W` / `--writable` | Habilita escrita (obrigatório desde 1.7.4) |
| `-i 127.0.0.1` | Bind apenas em loopback (ninguém da LAN acessa) |
| `-c user:pass` | Basic Auth |
| `--max-clients 5` | Limita conexões simultâneas |
| `-I` | Caminho do `index.html` customizado |
| `-t titleFixed=...` | Trava o título da aba |
| `tmux new -A -s main` | Cria ou reanexa sessão `main` |

## 8. PWA — Adicionar à Tela Inicial

1. Safari iOS → `https://...trycloudflare.com`.
2. Botão Compartilhar (□↑) → **Adicionar à Tela Inicial**.
3. Confirme nome ("Terminal") → Adicionar.
4. Toque no ícone — abre **standalone** (sem URL bar, tela cheia).

A magia vem dessas meta tags no nosso `index.html`:

```html
<meta name="apple-mobile-web-app-capable" content="yes">
<meta name="apple-mobile-web-app-status-bar-style" content="black-translucent">
<meta name="viewport" content="... viewport-fit=cover">
```

> **Limitação iOS:** o PWA "lembra" da URL atual. Como Quick Tunnel troca de URL,
> a cada restart do `cloudflared` você precisa reabrir a URL nova e recriar o ícone.
> Solução definitiva: Named Tunnel — veja `NAMED-TUNNEL.md`.

## 9. systemd — ttyd.service

Templates em `systemd/`. O `install.sh` substitui placeholders e instala em
`/etc/systemd/system/`. Manualmente:

```bash
# Edita o template e substitui __USER__ etc, depois:
sudo cp systemd/ttyd.service.template /etc/systemd/system/ttyd.service
# (substitua placeholders __USER__, __HOME__, __INSTALL_DIR__, __TTYD_BIN__, __TMUX_BIN__)
sudo systemctl daemon-reload
sudo systemctl enable --now ttyd
```

A senha vem de `/etc/ttyd-mobile/credentials` via `EnvironmentFile=`:

```bash
sudo install -d -m 0750 /etc/ttyd-mobile
echo "TTYD_CREDS=admin:$(openssl rand -base64 24 | tr -d '/+= \n' | head -c 24)" \
  | sudo tee /etc/ttyd-mobile/credentials
sudo chmod 0640 /etc/ttyd-mobile/credentials
```

## 10. systemd — cloudflared-quick.service + captura de URL

Quick Tunnels não têm config-file — a URL aparece no stderr a cada execução. Nosso
`bin/quick-tunnel.sh` faz pipe do output, extrai a URL via regex e grava em
`/var/lib/ttyd-mobile/url.txt`.

```bash
sudo cp bin/quick-tunnel.sh /opt/ttyd-mobile/bin/
sudo chmod +x /opt/ttyd-mobile/bin/quick-tunnel.sh
sudo cp systemd/cloudflared-quick.service.template /etc/systemd/system/cloudflared-quick.service
# substitua placeholders
sudo systemctl daemon-reload
sudo systemctl enable --now cloudflared-quick
```

Para descobrir a URL atual:

```bash
cat /var/lib/ttyd-mobile/url.txt
# ou:
/opt/ttyd-mobile/bin/show-url.sh --qr   # imprime QR no terminal
```

## 11. Segurança

Veja `SECURITY.md`. Resumo: senha forte (>=20 chars random), fail2ban, bind em
loopback, sem rodar como root, e — para uso sério — **migrar para Named Tunnel +
Cloudflare Access** (`NAMED-TUNNEL.md`).

## 12. Workflow tmux com a toolbar

Aba "tmux" da toolbar = botões para o prefix `C-a` + atalhos comuns. Como o ttyd
roda `tmux new -A -s main`, **todas as conexões caem na mesma sessão**:

- Aba 1 do Safari: vê janela 1.
- Aba 2 do Safari: vê **a mesma** janela 1 (espelhado).

Para multitarefa real, use **janelas do tmux** (não abas do Safari). Botões na aba
"tmux" da toolbar fazem isso com um toque.

## 13. Limpeza

```bash
sudo bash uninstall.sh
```

## 14. Referências

- ttyd: https://github.com/tsl0922/ttyd
- ttyd man: https://github.com/tsl0922/ttyd/blob/main/man/ttyd.man.md
- xterm.js: https://xtermjs.org
- cloudflared Quick Tunnel: https://developers.cloudflare.com/cloudflare-one/networks/connectors/cloudflare-tunnel/do-more-with-tunnels/trycloudflare/
- tmux: https://github.com/tmux/tmux/wiki
