Pre-release para teste. Não substitui a `v1.1.2`.
Pre-release for testing. It does not replace `v1.1.2`.

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/rogercrocha/smb-wizard-for-linux/v1.2.0-beta.1/smb-wizard.sh)
```

---

## Português

### Comportamento no boot
Três modos por montagem: **não esperar** (igual às versões anteriores, segue o padrão), **esperar sem bloquear** e **esperar e exigir sucesso**. Exibido na listagem e alterável em *Editar uma montagem*.

### Espera pelo servidor
O `mount.cifs` não retenta: contra um servidor que ainda não subiu ele falha em milissegundos, então aumentar o `TimeoutSec` não resolve. A nova unidade `smb-wizard-wait-<montagem>.service` sonda a porta 445 até o servidor responder, com prazo padrão de 10 minutos — dimensionado para uma queda de energia geral, em que modem, roteador e NAS voltam juntos e o servidor faz boot sujo.

### Modo automático
Varre a rede local na porta 445 (usando o `/dev/tcp` do bash, sem `nmap`), pede o login uma vez, lista os compartilhamentos e monta vários de uma vez com as perguntas comuns respondidas uma única vez. Quando o nome do servidor é resolvível pelo `getent`, oferece montar por nome em vez do IP.

### Checagem de dependências
Roda antes do menu, diz para que serve cada item e oferece instalar o que falta com o gerenciador do sistema (`apt`, `dnf`, `pacman`, `zypper`, `apk`, `rpm-ostree`), com os nomes de pacote mapeados por distribuição.

### Docker
Detectado no início. No modo automático, uma pergunta só resolve o ordenamento: *algum contêiner usa esta montagem pelo filesystem do host?*

### Correções
- Servidor e compartilhamento agora são obrigatórios. Um share vazio gerava `What=//servidor/`, que falhava só na montagem com `Invalid argument` depois de gravar os arquivos.
- O campo servidor aceita colagem estilo Windows (`\\servidor\share`).
- Avisos do `systemd-analyze` sobre unidades de terceiros (CasaOS, Docker) não aparecem mais como se fossem erros seus.
- `mount.cifs` ausente não mata mais o script inteiro.

---

## English

### Boot behaviour
Three per-mount modes: **do not wait** (the previous behaviour, still the default), **wait without blocking**, and **wait and require success**. Shown in the listing and changeable from *Edit a mount*.

### Server wait
`mount.cifs` does not retry: against a server that is not up yet it fails in milliseconds, so raising `TimeoutSec` buys nothing. The new `smb-wizard-wait-<mount>.service` polls port 445 until the server answers, with a 10-minute default sized for a general power cut, where modem, router and NAS all come back together and the server does a dirty boot.

### Automatic mode
Scans the local network on port 445 (via bash's `/dev/tcp`, no `nmap`), asks for the login once, lists the shares, and mounts several at once with the common questions answered a single time. When the server's name resolves through `getent`, it offers to mount by name instead of by address.

### Dependency check
Runs before the menu, says what each item is for, and offers to install what is missing with the system's own package manager (`apt`, `dnf`, `pacman`, `zypper`, `apk`, `rpm-ostree`), with package names mapped per distribution.

### Docker
Detected on startup. In automatic mode one question settles the ordering: *does any container use this mount through the host filesystem?*

### Fixes
- Server and share names are now required. An empty share produced `What=//server/`, which only failed at mount time with `Invalid argument`, after the files had been written.
- The server field accepts a Windows-style paste (`\\server\share`).
- `systemd-analyze` warnings about unrelated units (CasaOS, Docker) no longer show up as if they were your errors.
- A missing `mount.cifs` no longer kills the whole script.

---

**Aviso / Note:** grava unidades reais em `/etc/systemd/system`. Teste contra um compartilhamento de teste; *Excluir uma montagem* remove tudo que foi criado. / It writes real units under `/etc/systemd/system`. Try it against a test share; *Delete a mount* removes everything it created.
