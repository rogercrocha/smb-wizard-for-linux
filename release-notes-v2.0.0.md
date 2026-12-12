Agora é um assistente de verdade: pergunta só o que uma pessoa leiga sabe responder e escolhe o recomendado para o resto. O modo manual continua inteiro, no menu Avançado.
Now a real wizard: it asks only what a non-technical person can answer and picks the recommended setup for the rest. The manual mode is all still there, under Advanced.

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/rogercrocha/smb-wizard-for-linux/v2.0.0/smb-wizard.sh)
```

---

## Português

### Menu novo
A tela inicial mostra numa linha a situação das pastas da rede e oferece: Conectar pastas do NAS ou de outro computador, Ver minhas pastas conectadas, Mudar uma pasta conectada, Desconectar pastas, Verificar e consertar, e Avançado (modo manual).

### Conectar
Acha o NAS na rede e mostra cada aparelho pelo nome e pela marca, usando o nome (inclusive `.local`) em vez do endereço sempre que ele funciona. Antes do login, confere quais pastas estão abertas a visitantes, testa se dá para ler e gravar nelas (criando e apagando uma pasta oculta de teste) e oferece conectá-las primeiro, sem senha; as que forem conectadas assim saem da lista do login. Confere usuário e senha na hora e explica o erro em palavras simples, inclusive quando o NAS deixa entrar como visitante com a senha errada. Depois deixa marcar as pastas, diz onde elas vão aparecer, guarda à parte os arquivos locais que estiverem no caminho, pergunta quem pode abrir e se o Docker usa as pastas, explica o plano em frases e conecta, mostrando quantos itens cada pasta tem. Sempre no modo guardião, com a versão do SMB negociada.

### Quando o NAS não aparece
O assistente investiga antes de falar: rede deste computador, portas dos aparelhos que responderam, anúncios mDNS e a marca de cada aparelho (pela API do Synology, pelo authLogin do QNAP, pela página do painel e pelo fabricante da placa de rede). Mostra primeiro a causa provável (SMB desligado, aparelho que recusa este computador, só SMB1, aparelho anunciado mas inalcançável, rede maior que a busca, NAS desligado, outra rede ou Wi-Fi que isola) com o passo a passo da marca: Synology, QNAP, WD My Cloud, TrueNAS, Unraid, OpenMediaVault, Asustor, TerraMaster, UGREEN, Buffalo, Netgear ReadyNAS, roteadores ASUS, TP-Link e FRITZ!Box, Windows e Mac. Os caminhos de menu foram conferidos na documentação oficial de cada fabricante. Oferece esperar o NAS ligar (procura a cada 10 s por até 15 min), procurar de novo com mais tempo, digitar o endereço ou explicar como achá-lo.

### Mudar, desconectar, consertar
- Mudar: a senha do NAS mudou, quem pode abrir, programas que precisam da pasta, o NAS mudou de endereço, ou as opções técnicas.
- Desconectar: uma ou várias pastas de uma vez, avisando o que deixa de esperar por elas.
- Verificar e consertar: acha pastas travadas, conectadas do jeito antigo, abertas a todos os usuários e serviços dependentes parados, e conserta com uma confirmação só.

### Avançado
Listagem técnica, criar uma montagem à mão, descobrir e adicionar com todas as opções, editar, excluir, integração com NAS (listar, criar a partir de um modelo e testar os scripts de `/etc/smb-wizard/after-mount.d`), instalar ou atualizar o guardião e ver o registro dele, ver as unidades e as cópias de segurança, e os comandos de linha. Novo: `--version`.

### Atualizando
Nada muda nas montagens existentes. *Verificar e consertar* propõe passar as antigas para o modo guardião e tirar o `noperm`.

---

## English

### New menu
The home screen shows the state of your network folders in one line and offers: Connect folders from a NAS or another computer, See my connected folders, Change a connected folder, Disconnect folders, Check and fix, and Advanced (manual mode).

### Connect
Finds the NAS on the network and shows each device by name and brand, using the name (`.local` included) instead of the address whenever it works. Before the login, it checks which folders are open to guests, tests whether they can be read and written (creating and removing a hidden test folder) and offers to connect those first, with no password; folders connected that way leave the login list. Checks the user name and password right away and explains failures in plain words, including when the NAS lets a wrong password in as a guest. Then it lets you tick the folders, says where they will show up, moves aside any local files in the way, asks who may open them and whether Docker uses them, explains the plan in sentences and connects, showing how many items each folder has. Always in guard mode, with the SMB version negotiated.

### When the NAS is not found
The wizard investigates before it speaks: this computer's network, the ports of the devices that answered, mDNS announcements and each device's brand (from Synology's API, QNAP's authLogin, the admin page and the network card's maker). It shows the likely cause first (SMB off, a device refusing this computer, SMB1 only, a device that is announced but unreachable, a network larger than the search, the NAS off, another network or a Wi-Fi that keeps devices apart) with the steps for that brand: Synology, QNAP, WD My Cloud, TrueNAS, Unraid, OpenMediaVault, Asustor, TerraMaster, UGREEN, Buffalo, Netgear ReadyNAS, ASUS, TP-Link and FRITZ!Box routers, Windows and Mac. Menu paths were checked against each vendor's official documentation. It offers to wait for the NAS (searching every 10 s for up to 15 min), search again more slowly, type the address, or explain how to find it.

### Change, disconnect, fix
- Change: the NAS's password changed, who may open it, programs that need the folder, the NAS's address changed, or the technical options.
- Disconnect: one or several folders at once, saying what stops waiting for them.
- Check and fix: finds stuck folders, folders connected the old way, folders open to every user and stopped dependent services, and fixes them with one confirmation.

### Advanced
Technical listing, create a mount by hand, discover and add with every option, edit, delete, NAS integration (list, create from a template and test the scripts in `/etc/smb-wizard/after-mount.d`), install or update the guard and read its log, show the units and backups, and the command-line options. New: `--version`.

### Upgrading
Existing mounts are left as they are. *Check and fix* offers to move old ones to guard mode and drop `noperm`.

---

**Aviso / Note:** grava unidades reais em `/etc/systemd/system`; *Desconectar pastas* remove tudo o que foi criado. / It writes real units under `/etc/systemd/system`; *Disconnect folders* removes everything it created.
