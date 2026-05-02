# ssh-terminal — terminal do Pop!_OS no Safari do iPhone

Acesso completo ao terminal do seu Pop!_OS 24.04 pelo Safari do iPhone, com toolbar
touch para teclas que o teclado do iOS não tem (Esc, Ctrl, Tab, setas, F1–F12,
atalhos do tmux, vim e nano), via Cloudflare Quick Tunnel **gratuito e sem domínio
próprio**.

```
[ iPhone Safari ] -- HTTPS --> [ *.trycloudflare.com ] -- TLS outbound -->
   [ cloudflared ] --> [ ttyd :7681 (basic auth) ] --> [ tmux new -A -s main ] --> [ bash ]
```

## TL;DR

```bash
git clone <este-repo> ssh-terminal && cd ssh-terminal
sudo bash install.sh
# espere o output mostrar a URL e a senha gerada, abra no Safari do iPhone
```

O `install.sh` faz **tudo**:

1. `apt install ttyd tmux cloudflared qrencode imagemagick fail2ban`
2. Adiciona o repositório APT da Cloudflare se necessário
3. Copia `www/index.html` (com toolbar) para `/opt/ttyd-mobile/`
4. Instala `~/.tmux.conf` perfilado para mobile (com backup do existente)
5. Gera senha forte e salva em `/etc/ttyd-mobile/credentials` (modo 0640)
6. Cria 2 unidades systemd: `ttyd.service` e `cloudflared-quick.service`
7. Configura jail `fail2ban` contra brute force
8. Inicia tudo e imprime a URL + senha + QR code

## Estrutura do projeto

```
ssh-terminal/
├── install.sh                  # Instalador one-shot
├── uninstall.sh                # Cleanup
├── www/
│   └── index.html              # Página customizada com toolbar (servida pelo ttyd -I)
├── bin/
│   ├── quick-tunnel.sh         # Wrapper que captura URL do cloudflared
│   ├── show-url.sh             # Helper: mostra URL atual / QR / copia
│   └── status.sh               # Helper: status consolidado
├── systemd/
│   ├── ttyd.service.template
│   └── cloudflared-quick.service.template
├── config/
│   └── tmux.conf               # Perfil tmux para mobile (prefix C-a, mouse on)
├── scripts/
│   └── test.sh                 # Verificação pós-instalação
└── docs/
    ├── TUTORIAL.md             # Tutorial completo passo-a-passo
    ├── SECURITY.md             # Considerações de segurança e endurecimento
    ├── TROUBLESHOOTING.md      # Erros comuns
    └── NAMED-TUNNEL.md         # Migração para URL fixa (Named Tunnel)
```

## Pré-requisitos

- **Pop!_OS 24.04** (ou qualquer Ubuntu noble). Outras versões podem funcionar; o
  repositório APT do `cloudflared` exige `noble`.
- Acesso `sudo`.
- Conexão de Internet (durante install: APT + Cloudflare; durante uso: cloudflared
  faz outbound TLS, **não precisa abrir porta no roteador**).
- Um iPhone (qualquer modelo recente com Safari e iOS 14+).

## Instalação

```bash
sudo bash install.sh
```

Opções:

| Flag | Efeito |
|---|---|
| `--password XYZ`     | Usa senha específica em vez de gerar |
| `--user joao`        | Instala para outro usuário (default: o que invocou sudo) |
| `--skip-deps`        | Pula `apt-get` (assume já instalado) |
| `--no-fail2ban`      | Não instala/configura fail2ban |
| `--uninstall`        | Atalho para `uninstall.sh` |

Após o término o script imprime:

```
[+]  Usuario web:  admin
[+]  Senha web:    Hk3pXa9...
[+]  URL publica:  https://random-words-1234-abcd.trycloudflare.com
[+]  QR code para abrir no iPhone:
       █▀▀▀▀▀█  ▄ █  ▄▀▄ █▀▀▀▀▀█
       █ ███ █ ▀█▀▀▀▄▄▀█ █ ███ █
       ...
```

Aponte a câmera do iPhone para o QR. Login. Toque em **Compartilhar → Adicionar à
Tela Inicial** para virar PWA standalone (sem URL bar).

## Uso

### A toolbar

Cinco abas (Mods | tmux | vim | nano | F-keys | Extra):

- **Mods**: `Esc`, `Tab`, sticky `Ctrl`/`Alt`/`Shift`, setas, Home/End/PgUp/PgDn,
  caracteres difíceis (`|`, `\`, `~`, `$`, ...), Ctrl+C/D/R/L/Z prontos.
- **tmux**: prefix `C-a` + atalho. Botões: nova janela, próxima/anterior, splits
  `|` e `-`, próximo painel, zoom, detach, scroll mode, rename.
- **vim**: `Esc`, `:w`/`:q`/`:wq`, `i`/`a`/`o`, `dd`/`yy`/`p`, `gg`/`G`,
  busca `/`/`*`/`n`.
- **nano**: `^X`/`^O`/`^W`/`^K`/`^U`/`^G`/`^A`/`^E`.
- **F-keys**: F1–F12.
- **Extra**: paste do clipboard, copiar seleção, ajustar fonte, limpar, recarregar,
  alternar cursor app/normal, atalhos comuns (`sudo !!`, `cd ~`, `ls -lah`, ...).

### Sticky modifiers

Toque em `Ctrl` (vira azul) → próxima tecla é interpretada como `Ctrl+tecla`. Sticky
limpa automaticamente após o uso. Múltiplos modificadores podem ser combinados.

### tmux multi-janela

Como o ttyd executa `tmux new -A -s main`, todas as conexões caem na mesma sessão.
Use as **janelas do tmux** (não abas do Safari) para multitarefa:

| Botão | Equivalente |
|---|---|
| novo  | `C-a c` |
| prox  | `C-a n` |
| ant   | `C-a p` |
| w0–w4 | `C-a 0..4` |
| split | / split - | `C-a |` ou `C-a -` |
| prox painel | `C-a o` |
| zoom | `C-a z` |
| detach | `C-a d` |

Se a conexão cair (Safari background, troca de Wi-Fi para 5G), `tmux` no servidor
continua. Reabra a URL e reanexa instantaneamente.

## Verificação

```bash
sudo bash scripts/test.sh
# OK: ttyd instalado, ativo, 7681 escutando, URL publica acessivel, ...
```

Status rápido:

```bash
sudo /opt/ttyd-mobile/bin/status.sh
sudo /opt/ttyd-mobile/bin/show-url.sh --qr   # imprime QR no terminal
```

Logs:

```bash
sudo journalctl -u ttyd -f
sudo journalctl -u cloudflared-quick -f
sudo tail -f /var/log/cloudflared-quick.log
```

## Limitações conhecidas (Quick Tunnel)

- **A URL muda a cada restart do `cloudflared`** (e a cada reboot). Você terá que
  reabrir a nova URL no iPhone e recriar o ícone na home. Para URL fixa veja
  [docs/NAMED-TUNNEL.md](docs/NAMED-TUNNEL.md).
- 200 requests concorrentes no Quick Tunnel (suficiente para uso pessoal — cada
  aba é 1 WebSocket).
- Sem SLA. Cloudflare pode encerrar Quick Tunnels a qualquer momento.
- `*.trycloudflare.com` é parcialmente público — não confie na URL como segurança;
  veja [docs/SECURITY.md](docs/SECURITY.md).

## Segurança — leitura obrigatória

Você está expondo um **shell** numa URL pública. Antes de usar diariamente:

1. Confirme senha forte: `sudo cat /etc/ttyd-mobile/credentials` (deve ter 24+ chars).
2. fail2ban ativo: `sudo fail2ban-client status ttyd`.
3. Para uso sério (não pessoal), migre para Named Tunnel + Cloudflare Access (OAuth
   Google/GitHub na frente do ttyd). Veja `docs/NAMED-TUNNEL.md`.

Detalhes em [docs/SECURITY.md](docs/SECURITY.md).

## Desinstalação

```bash
sudo bash uninstall.sh
# remove servicos, /opt/ttyd-mobile, /etc/ttyd-mobile, /var/lib/ttyd-mobile,
# fail2ban jail. Mantem ttyd/tmux/cloudflared APT instalados.
```

## Tutorial completo

Para entender cada peça (e fazer manualmente sem o `install.sh`), veja
[docs/TUTORIAL.md](docs/TUTORIAL.md).

## Licença

MIT. Use, modifique, distribua à vontade.
