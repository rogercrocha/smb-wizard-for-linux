Versão estável. Substitui a `v1.1.2` e inclui tudo o que veio na `v1.2.0-beta.1`.
Stable release. It replaces `v1.1.2` and includes everything from `v1.2.0-beta.1`.

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/rogercrocha/smb-wizard-for-linux/v1.3.0/smb-wizard.sh)
```

---

## Português

### Modo guardião (recomendado)
O boot nunca espera o compartilhamento. Um timer (`smb-wizard-guard.timer`, a cada 30 s) monta assim que o servidor responde na porta 445, remonta um compartilhamento que travou depois de o servidor reiniciar e, quando as montagens voltam, liga ou reinicia os serviços dependentes (um contêiner fica preso à montagem morta com que foi iniciado). Falhas de login esperam mais a cada tentativa, por servidor, para não disparar o bloqueio automático do NAS. Pontos de montagem vazios ficam imutáveis, para nada gravar na pasta local com o compartilhamento fora. Registro em `journalctl -u smb-wizard-guard`.

Motivo: nos modos de espera, o `remote-fs.target` segura o `systemd-user-sessions`, então, com o NAS fora, usuários comuns não entram nem por SSH e os serviços de usuário não sobem; e, vencido o prazo, a montagem falha de vez sem nova tentativa.

### Permissões por usuário no lugar do noperm
Com `noperm` o cliente não confere nada e qualquer processo da máquina lê e grava no compartilhamento. As montagens novas perguntam quem pode usar os arquivos: o usuário que rodou o sudo (padrão, `uid`/`gid`, 0660/0770, conferido pelo kernel), outro usuário ou todos (o comportamento antigo). *Editar uma montagem* ganhou a opção *Permissões*.

### Remontagem segura
Remontar não derruba mais o Docker. O wizard para os serviços dependentes (e o `docker.socket`), desmonta com `umount -l`, monta de novo, religa o que estava rodando e roda os scripts da integração com NAS. O *Editar* usa esse caminho em vez de reiniciar a unidade `.mount`, que parava o Docker e o deixava parado.

### Integração com NAS
Executáveis em `/etc/smb-wizard/after-mount.d/` rodam como root toda vez que compartilhamentos voltam (pelo guardião ou por uma remontagem), com os pontos de montagem como argumentos. Serve para reabrir um aplicativo que lê arquivos do NAS, reiniciar um contêiner, reindexar uma biblioteca de mídia ou mandar uma notificação.

### Linha de comando
- `--guard-all`: passa todas as montagens SMB para o modo guardião sem desmontar nada (cópia das unidades em `/etc/smb-wizard/backup/<data>/`).
- `--owner <usuario|todos>`: define quem pode usar os arquivos em todas as montagens.
- `--remount`: remonta todas com a remontagem segura.
- `--install-guard`: instala ou atualiza o guardião.

### Vindo da v1.2.0-beta.1
Três modos de comportamento no boot além do guardião, espera pelo servidor (`smb-wizard-wait-<montagem>.service`), modo automático (varre a rede e monta vários compartilhamentos de uma vez), checagem de dependências com instalação pelo gerenciador do sistema e detecção do Docker. Detalhes nas notas da `v1.2.0-beta.1`.

### Correções
- Nomes de unidade escapados pelo systemd (`\x2d`, de pontos de montagem com hífen) perdiam a barra invertida ao gravar as opções, e a montagem quebrava depois de *Permissões* ou `--owner`.
- *Excluir* → *Remover todas* apaga só os arquivos de credencial das montagens listadas.
- Mover o conteúdo de um ponto de montagem que não está vazio para `<pasta>-local` agora funciona.
- Remover a unidade de espera não a para mais antes, o que desmontava o compartilhamento e parava o Docker pelo `Requires=`.
- Trocar o modo de boot no *Editar* não remonta mais.
- A documentação dizia que os modos de espera não bloqueiam o SSH; bloqueiam para usuários que não são root.

### Atualizando
As montagens existentes não mudam sozinhas. Para passar tudo para o modo guardião, dar as montagens ao seu usuário e remontar sem derrubar o Docker:

```bash
sudo ./smb-wizard.sh --guard-all --owner "$USER" --remount
```

---

## English

### Guard mode (recommended)
Boot never waits for the share. A timer (`smb-wizard-guard.timer`, every 30 s) mounts as soon as the server answers on port 445, remounts a share that got stuck after the server rebooted and, once the mounts are back, starts or restarts the dependent services (a container keeps the dead mount it was started with). Failed logins back off per server, so they cannot trip the NAS auto-block. Empty mount points are made immutable, so nothing writes into the local directory while the share is away. Logs in `journalctl -u smb-wizard-guard`.

Why: in the waiting modes `remote-fs.target` holds `systemd-user-sessions`, so while the NAS is down regular users cannot log in, not even over SSH, and user services do not start; and once the deadline passes the mount fails for good and nothing retries it.

### Per-user permissions instead of noperm
With `noperm` the client checks nothing and every process on the machine reads and writes the share. New mounts ask who may use the files: the user who ran sudo (default, `uid`/`gid`, 0660/0770, enforced by the kernel), another user, or everyone (the old behaviour). *Edit a mount* gains a *Permissions* option.

### Safe remount
Remounting no longer takes Docker down. The wizard stops the dependent services (and `docker.socket`), unmounts with `umount -l`, mounts again, starts what was running and runs the NAS integration scripts. *Edit* uses this instead of restarting the `.mount` unit, which stopped Docker and left it down.

### NAS integration
Executables in `/etc/smb-wizard/after-mount.d/` run as root every time shares come back (through the guard or a remount), with the mount points as arguments. Use it to reopen an app that reads files from the NAS, restart a container, rescan a media library or send a notification.

### Command line
- `--guard-all`: switches every SMB mount to guard mode without unmounting anything (units backed up to `/etc/smb-wizard/backup/<date>/`).
- `--owner <user|all>`: sets who may use the files on every mount.
- `--remount`: remounts all of them with the safe remount.
- `--install-guard`: installs or updates the guard.

### From v1.2.0-beta.1
Three boot behaviour modes besides the guard, server wait (`smb-wizard-wait-<mount>.service`), automatic mode (scans the network and mounts several shares at once), a dependency check that installs through the system's package manager, and Docker detection. Details in the `v1.2.0-beta.1` notes.

### Fixes
- Unit names escaped by systemd (`\x2d`, from mount points with a hyphen) lost their backslash when the options were written, breaking the mount after *Permissions* or `--owner`.
- *Delete* → *Remove all* deletes only the listed mounts' credential files.
- Moving the contents of a non-empty mount point to `<dir>-local` now works.
- Removing a wait unit no longer stops it first, which unmounted the share and stopped Docker through `Requires=`.
- Switching boot mode in *Edit* no longer remounts.
- The docs said the waiting modes do not block SSH; they do, for non-root users.

### Upgrading
Existing mounts do not change by themselves. To move everything to guard mode, give the mounts to your user and remount without taking Docker down:

```bash
sudo ./smb-wizard.sh --guard-all --owner "$USER" --remount
```

---

**Aviso / Note:** grava unidades reais em `/etc/systemd/system`; *Excluir uma montagem* remove tudo o que foi criado. / It writes real units under `/etc/systemd/system`; *Delete a mount* removes everything it created.
