#!/usr/bin/env bash
# smb-wizard.sh
# Gerenciador interativo de montagens SMB via systemd.
# Interactive SMB mount manager via systemd.

set -euo pipefail

UNIT_DIR="/etc/systemd/system"

# ╔══════════════════════════════════════════════════════════════╗
# ║  DETECÇÃO DE IDIOMA / LANGUAGE DETECTION                     ║
# ╚══════════════════════════════════════════════════════════════╝

detect_lang() {
  local lang="${LANG:-${LANGUAGE:-${LC_ALL:-}}}"
  lang="${lang,,}"
  if [[ "$lang" == pt* ]]; then
    echo "pt"
  else
    echo "en"
  fi
}

LANG_CODE="$(detect_lang)"

# ── Strings PT ───────────────────────────────────────────────────────────────
msg_pt() {
  case "$1" in
    title)           echo "Gerenciador de Montagens SMB" ;;
    title_by)        echo "por rogercrocha" ;;
    thanks_line1)    echo "Obrigado por usar o meu script!" ;;
    thanks_line2)    echo "Se achou útil, considere deixar uma estrela no GitHub:" ;;
    menu_list)       echo "Listar montagens" ;;
    menu_create)     echo "Criar uma montagem" ;;
    menu_auto)       echo "Descobrir e adicionar (automático)" ;;
    menu_edit)       echo "Editar uma montagem" ;;
    menu_delete)     echo "Excluir uma montagem" ;;
    menu_exit)       echo "Sair" ;;
    menu_choose)     echo "Escolha [0/1/2/3/4/5]: " ;;
    press_enter)     echo "Pressione ENTER para continuar..." ;;
    menu_invalid)    echo "Opção inválida." ;;
    leaving)         echo "Saindo." ;;
    no_mounts)       echo "Nenhuma montagem SMB configurada." ;;
    mounts_found)    echo "Montagens SMB configuradas:" ;;
    mounts_avail)    echo "Montagens disponíveis:" ;;
    server_lbl)      echo "Servidor" ;;
    mount_lbl)       echo "Montagem" ;;
    status_lbl)      echo "Status" ;;
    cred_lbl)        echo "Credenciais" ;;
    unit_lbl)        echo "Unidade" ;;
    status_active)   echo "ativo" ;;
    status_failed)   echo "falhou" ;;
    status_inactive) echo "inativo" ;;
    status_unknown)  echo "desconhecido" ;;
    cred_undef)      echo "não definido" ;;
    remove_all)      echo "Remover todas" ;;
    cancel)          echo "Cancelar" ;;
    choose_num)      echo "Escolha [0 / número / T]: " ;;
    cancelled)       echo "Cancelado." ;;
    aborted)         echo "Abortado." ;;
    invalid_opt)     echo "Opção inválida. Abortado." ;;
    will_remove)     echo "O seguinte será removido:" ;;
    confirm_remove)  echo "Confirma a remoção? [y/N]: " ;;
    unmounting)      echo "==> Desmontando..." ;;
    unmounted)       echo "    Desmontado:" ;;
    already_unmnt)   echo "    Já desmontado:" ;;
    unmount_fail)    echo "    Falha ao desmontar:" ;;
    disabling)       echo "==> Desabilitando unidades..." ;;
    disabled)        echo "    Desabilitado:" ;;
    removing_units)  echo "==> Removendo arquivos de unidade..." ;;
    removing_creds)  echo "==> Removendo credenciais..." ;;
    removing_dirs)   echo "==> Removendo diretórios de montagem..." ;;
    removed)         echo "    Removido:" ;;
    ignored_dir)     echo "    Ignorado (não vazio ou inexistente):" ;;
    reloading)       echo "==> Recarregando systemd..." ;;
    done)            echo "Pronto." ;;
    no_cifs)         echo "ERRO: cifs-utils não encontrado. Instale antes de continuar." ;;
    dep_checking)    echo "==> Verificando dependências..." ;;
    dep_ok)          echo "ok" ;;
    dep_missing)     echo "FALTA" ;;
    dep_opt)         echo "falta (opcional)" ;;
    dep_all_ok)      echo "    Tudo presente." ;;
    dep_warn)        echo "AVISO: faltam dependências:" ;;
    dep_no_pkgmgr)   echo "Não reconheci o gerenciador de pacotes. Instale manualmente:" ;;
    dep_will_run)    echo "Comando que será executado:" ;;
    dep_install_q)   echo "Instalar agora? [Y/n]: " ;;
    dep_refreshing)  echo "==> Atualizando a lista de pacotes..." ;;
    dep_installing)  echo "==> Instalando..." ;;
    dep_install_ok)  echo "    Instalação concluída." ;;
    dep_install_failed) echo "ERRO: a instalação falhou. Instale manualmente:" ;;
    dep_still_missing) echo "AVISO: ainda faltam:" ;;
    dep_no_sudo)     echo "ERRO: você não é root e o sudo não está instalado — nada aqui vai funcionar." ;;
    dep_immutable)   echo "AVISO: sistema imutável — a instalação só passa a valer depois de reiniciar." ;;
    dep_degraded)    echo "AVISO: sem as essenciais, só dá para listar, editar e excluir montagens já existentes." ;;
    dep_use_mountcifs) echo "montar compartilhamentos SMB (essencial)" ;;
    dep_use_systemd) echo "gerar e controlar as unidades (essencial)" ;;
    dep_use_smbclient) echo "testar o acesso e listar compartilhamentos (modo automático)" ;;
    dep_use_ip)      echo "varrer a rede no modo automático" ;;
    dep_use_tput)    echo "menus navegáveis por setas" ;;
    dep_use_nmblookup) echo "mostrar nomes dos servidores na varredura" ;;
    docker_found)    echo "==> Docker detectado:" ;;
    docker_found2)   echo "    As montagens podem ser ordenadas antes dele; o wizard pergunta na criação." ;;
    docker_none)     echo "==> Docker não detectado." ;;
    docker_none2)    echo "    Sem Docker não há contêiner para ordenar atrás da montagem. Se instalar" ;;
    docker_none3)    echo "    depois, volte em Editar uma montagem -> Serviços dependentes." ;;
    docker_sec)      echo "==> Contêineres e esta montagem" ;;
    docker_why1)     echo "    Se algum contêiner usa esta montagem por bind mount do filesystem do host," ;;
    docker_why2)     echo "    ele precisa iniciar só depois dela — senão sobe contra um diretório vazio e" ;;
    docker_why3)     echo "    os arquivos parecem ter desaparecido lá dentro." ;;
    docker_cost1)    echo "    Em troca, isto passa a depender da montagem e não inicia se ela falhar:" ;;
    docker_q)        echo "Algum contêiner usa esta montagem pelo filesystem do host? [y/N]: " ;;
    docker_absent1)  echo "    Docker não detectado — nenhum contêiner para ordenar." ;;
    rec_title)       echo "==> Antes de começar, três recomendações:" ;;
    rec_dhcp)        echo "    1. Se o servidor pega IP por DHCP, reserve o IP no roteador ou monte por" ;;
    rec_dhcp2)       echo "       nome. Um IP que muda quebra a montagem em silêncio no próximo boot." ;;
    rec_names)       echo "    2. Compartilhamentos sem espaços e sem acentos dão menos trabalho depois." ;;
    rec_names2)      echo "       O wizard lida com eles, mas o caminho local sai diferente do nome do" ;;
    rec_names3)      echo "       share, e espaços atrapalham em docker-compose e no fstab." ;;
    rec_boot)        echo "    3. Se o servidor liga mais devagar que esta máquina, escolha o modo de" ;;
    rec_boot2)       echo "       boot \"esperar\" e aceite a espera pelo servidor." ;;
    hint_ip1)        echo "    DICA: você está montando por IP. Se ele vier de DHCP, reserve-o no" ;;
    hint_ip2)        echo "          roteador — senão a montagem quebra quando o endereço mudar." ;;
    hint_name_q)     echo "Usar o nome em vez do IP? (sobrevive a troca de endereço) [Y/n]: " ;;
    hint_name_using) echo "    Usando:" ;;
    hint_netbios1)   echo "    NOTA: este nome veio do NetBIOS, que o systemd não resolve. Mantendo o IP" ;;
    hint_netbios2)   echo "          para que a espera pelo servidor no boot funcione." ;;
    ask_server)      echo "Servidor SMB (nome do host ou IP): " ;;
    ask_share)       echo "Nome do compartilhamento: " ;;
    ask_mount)       echo "Ponto de montagem local (ex: $MOUNT_BASE/<nome>): " ;;
    ask_user)        echo "Nome de usuário SMB: " ;;
    ask_pass)        echo "Senha SMB: " ;;
    ask_domain)      echo "Domínio/Grupo de Trabalho (ENTER se não usado): " ;;
    ask_smbver)      echo "Versão SMB (ex: 3.0, 3.1.1, 2.1) [3.0]: " ;;
    mount_required)  echo "O caminho é obrigatório. Digite o ponto de montagem." ;;
    server_required) echo "O servidor é obrigatório. Digite o nome do host ou o IP." ;;
    share_required)  echo "O compartilhamento é obrigatório — //servidor/ sozinho não é montável." ;;
    share_detected)  echo "Compartilhamento detectado no que você digitou (ENTER aceita):" ;;
    summary)         echo "==> Resumo da configuração:" ;;
    sum_server)      echo "    Servidor:    " ;;
    sum_mount)       echo "    Montagem:    " ;;
    sum_unit)        echo "    Unidade:     " ;;
    sum_cred)        echo "    Credenciais: " ;;
    sum_smbver)      echo "    Versão SMB:  " ;;
    sum_domain)      echo "    Domínio:     " ;;
    sum_nodomain)    echo "(nenhum)" ;;
    proceed)         echo "Prosseguir? [y/N]: " ;;
    warn_nonempty)   echo "AVISO: o diretório já existe e contém arquivos:" ;;
    warn_hidden)     echo "Se prosseguir, esses arquivos ficarão ocultos enquanto montado." ;;
    dir_choice)      echo "O que deseja fazer?" ;;
    dir_move_short)  echo "Mover conteúdo para pasta com sufixo -local e usar a pasta limpa" ;;
    dir_proceed_short) echo "Prosseguir mesmo assim (conteúdo ficará oculto enquanto montado)" ;;
    dir_abort_short) echo "Abortar" ;;
    moving)          echo "==> Movendo conteúdo para pasta com sufixo -local" ;;
    moved_to)        echo "    Conteúdo movido para:" ;;
    warn_proceed)    echo "AVISO: prosseguindo. Conteúdo ficará oculto enquanto montado." ;;
    creating_mp)     echo "==> Criando ponto de montagem:" ;;
    creating_cred)   echo "==> Criando arquivo de credenciais:" ;;
    writing_cred)    echo "==> Escrevendo credenciais..." ;;
    generating)      echo "==> Gerando unidade systemd:" ;;
    validating)      echo "==> Validando unidade..." ;;
    unit_error)      echo "ERRO: a unidade tem problemas. Abortando." ;;
    reloading_sd)    echo "==> Recarregando systemd" ;;
    enabling)        echo "==> Habilitando e montando:" ;;
    unit_status)     echo "==> Status da unidade:" ;;
    mp_contents)     echo "==> Conteúdo do ponto de montagem:" ;;
    success)         echo "Pronto. Montagem configurada com sucesso." ;;
    remove_done)     echo "Pronto." ;;
    unit_exists)     echo "AVISO: já existe uma unidade com este nome:" ;;
    overwrite_q)     echo "Sobrescrever a unidade existente? [y/N]: " ;;
    edit_choose_mount) echo "Escolha qual editar [0/número]: " ;;
    edit_what)       echo "O que deseja editar?" ;;
    edit_opt_creds)  echo "Credenciais (usuário/senha/domínio)" ;;
    edit_opt_smbver) echo "Versão SMB" ;;
    edit_choose_field) echo "Escolha [0/1/2/3/4]: " ;;
    cred_not_found)  echo "Arquivo de credenciais não encontrado:" ;;
    current_smbver)  echo "Versão SMB atual:" ;;
    remounting)      echo "==> Remontando:" ;;
    edit_done)       echo "Pronto. Edição concluída." ;;
    preflight_check) echo "==> Testando acesso ao compartilhamento:" ;;
    preflight_ok)    echo "    Acesso confirmado." ;;
    preflight_failed) echo "ERRO: não foi possível acessar o compartilhamento. Detalhes:" ;;
    preflight_aborted) echo "Abortando antes de gravar arquivos. Corrija e tente novamente." ;;
    preflight_skipped) echo "AVISO: smbclient não instalado, pulando teste de acesso." ;;
    auth_failed_hint) echo "==> Falha de autenticação: credenciais rejeitadas pelo servidor." ;;
    auth_retry_q)    echo "Reentrar usuário/senha e tentar de novo? [Y/n]: " ;;
    auth_attempts_left) echo "Tentativas restantes:" ;;
    auth_max_reached) echo "Limite de tentativas atingido. Abortando para evitar bloqueio no servidor." ;;
    enable_failed)   echo "ERRO: a montagem falhou ao subir. Status:" ;;
    rollback_q)      echo "Remover os arquivos recém-criados (.mount e .cred)? [Y/n]: " ;;
    rollback_doing)  echo "==> Revertendo arquivos criados..." ;;
    rollback_done)   echo "    Rollback concluído." ;;
    rollback_kept)   echo "    Arquivos mantidos. Use a opção Excluir para limpar depois." ;;
    boot_q)          echo "Como o boot deve tratar esta montagem?" ;;
    boot_opt_nowait) echo "Não esperar — o boot segue e a montagem sobe em segundo plano (padrão)" ;;
    boot_opt_wait)   echo "Esperar a conexão, mas seguir o boot se falhar (recomendado p/ servidores)" ;;
    boot_opt_require) echo "Esperar e exigir sucesso — o boot fica degradado se a montagem falhar" ;;
    ask_boot_timeout) echo "Tempo máximo de espera no boot, em segundos [90]: " ;;
    boot_lbl)        echo "Boot" ;;
    sum_boot)        echo "    Boot:        " ;;
    boot_mode_nowait) echo "não espera" ;;
    boot_mode_wait)  echo "espera (não bloqueia)" ;;
    boot_mode_require) echo "espera (obrigatória)" ;;
    boot_warn_require) echo "AVISO: se o servidor estiver fora do ar, o boot esperará até o tempo limite e terminará em estado degradado." ;;
    wait_online_check) echo "==> Verificando se o sistema aguarda a rede antes de concluir o boot..." ;;
    wait_online_ok)  echo "    OK, já habilitado:" ;;
    wait_online_off) echo "AVISO: serviço encontrado, porém desabilitado. Sem ele o network-online.target conclui de imediato e a montagem tende a falhar no boot:" ;;
    wait_online_enable_q) echo "Habilitar agora? [Y/n]: " ;;
    wait_online_enabled) echo "    Habilitado:" ;;
    wait_online_none) echo "AVISO: nenhum serviço wait-online encontrado (NetworkManager/systemd-networkd). A montagem pode ser tentada antes de a rede estar pronta." ;;
    deps_q)          echo "Serviços que devem iniciar só depois desta montagem (ex: docker.service; ENTER p/ nenhum): " ;;
    deps_pick)       echo "Quais serviços devem iniciar só depois desta montagem?" ;;
    deps_hint)       echo "(ESPAÇO marca/desmarca, ENTER confirma, ESC não escolhe nenhum)" ;;
    deps_other)      echo "Outro — digitar nomes manualmente" ;;
    deps_chosen)     echo "    Escolhidos:" ;;
    deps_nothing)    echo "    Nenhum serviço escolhido." ;;
    edit_opt_deps)   echo "Serviços dependentes" ;;
    current_deps)    echo "Serviços dependentes atuais:" ;;
    deps_none_now)   echo "(nenhum)" ;;
    deps_updating)   echo "==> Atualizando dependências de serviço..." ;;
    auto_need_smbclient) echo "ERRO: o modo automático precisa do smbclient. Instale com: sudo apt install smbclient" ;;
    auto_no_net)     echo "AVISO: não foi possível determinar a rede local. Informe o servidor manualmente." ;;
    auto_scanning)   echo "==> Varrendo a rede por servidores SMB:" ;;
    auto_scan_wait)  echo "    (leva alguns segundos)" ;;
    auto_wide_net)   echo "    AVISO: sua rede é maior que /24; varrendo apenas a faixa do seu próprio IP." ;;
    auto_found)      echo "    Servidores encontrados:" ;;
    auto_pick_host)  echo "Escolha o servidor:" ;;
    auto_manual_host) echo "Digitar o endereço manualmente" ;;
    auto_listing)    echo "==> Listando compartilhamentos de" ;;
    auto_shares_found) echo "    Compartilhamentos encontrados:" ;;
    auto_list_failed) echo "ERRO: não foi possível listar os compartilhamentos. Detalhes:" ;;
    auto_no_shares)  echo "ERRO: nenhum compartilhamento de disco visível com essas credenciais." ;;
    auto_pick_shares) echo "Quais compartilhamentos deseja montar?" ;;
    auto_none_chosen) echo "Nenhum compartilhamento escolhido. Nada a fazer." ;;
    auto_ask_base)   echo "Diretório base para as montagens [$MOUNT_BASE]: " ;;
    auto_summary)    echo "==> Resumo — montagens a criar:" ;;
    auto_exists_mark) echo "JÁ EXISTE" ;;
    auto_overwrite_q) echo "Sobrescrever as que já existem? (não = pular) [y/N]: " ;;
    auto_skipping)   echo "    Pulando (já existe):" ;;
    auto_done)       echo "Pronto. Montagens configuradas:" ;;
    deps_writing)    echo "==> Criando dependências de serviço..." ;;
    deps_written)    echo "    Dependência criada:" ;;
    deps_unknown)    echo "    AVISO: serviço não encontrado, ignorado:" ;;
    deps_removing)   echo "==> Removendo dependências de serviço..." ;;
    edit_opt_boot)   echo "Comportamento no boot" ;;
    current_boot)    echo "Comportamento atual no boot:" ;;
    wait_srv_hint1)  echo "O mount.cifs não fica tentando: se o servidor ainda não subiu, ele falha em" ;;
    wait_srv_hint2)  echo "milissegundos e a montagem desiste — aumentar o tempo limite não adianta." ;;
    wait_srv_hint3)  echo "O wizard pode gerar um serviço que aguarda a porta SMB do servidor responder" ;;
    wait_srv_hint4)  echo "antes de tentar montar (útil quando o NAS demora mais para ligar que este PC)." ;;
    wait_srv_q)      echo "Aguardar o servidor ficar disponível antes de montar? [Y/n]: " ;;
    ask_wait_timeout) echo "Tempo máximo de espera pelo servidor, em segundos [600]: " ;;
    wait_srv_lbl)    echo "aguarda servidor" ;;
    generating_wait) echo "==> Gerando serviço de espera pelo servidor:" ;;
    removing_wait)   echo "==> Removendo serviços de espera pelo servidor..." ;;
    wait_srv_none)   echo "(sem espera pelo servidor)" ;;
  esac
}

# ── Strings EN ───────────────────────────────────────────────────────────────
msg_en() {
  case "$1" in
    title)           echo "SMB Mount Manager" ;;
    title_by)        echo "by rogercrocha" ;;
    thanks_line1)    echo "Thanks for using my script!" ;;
    thanks_line2)    echo "If you found it useful, consider leaving a star on GitHub:" ;;
    menu_list)       echo "List mounts" ;;
    menu_create)     echo "Create a mount" ;;
    menu_auto)       echo "Discover and add (automatic)" ;;
    menu_edit)       echo "Edit a mount" ;;
    menu_delete)     echo "Delete a mount" ;;
    menu_exit)       echo "Exit" ;;
    menu_choose)     echo "Choose [0/1/2/3/4/5]: " ;;
    press_enter)     echo "Press ENTER to continue..." ;;
    menu_invalid)    echo "Invalid option." ;;
    leaving)         echo "Leaving." ;;
    no_mounts)       echo "No SMB mounts configured." ;;
    mounts_found)    echo "Configured SMB mounts:" ;;
    mounts_avail)    echo "Available mounts:" ;;
    server_lbl)      echo "Server" ;;
    mount_lbl)       echo "Mount" ;;
    status_lbl)      echo "Status" ;;
    cred_lbl)        echo "Credentials" ;;
    unit_lbl)        echo "Unit" ;;
    status_active)   echo "active" ;;
    status_failed)   echo "failed" ;;
    status_inactive) echo "inactive" ;;
    status_unknown)  echo "unknown" ;;
    cred_undef)      echo "not defined" ;;
    remove_all)      echo "Remove all" ;;
    cancel)          echo "Cancel" ;;
    choose_num)      echo "Choose [0 / number / T]: " ;;
    cancelled)       echo "Cancelled." ;;
    aborted)         echo "Aborted." ;;
    invalid_opt)     echo "Invalid option. Aborted." ;;
    will_remove)     echo "The following will be removed:" ;;
    confirm_remove)  echo "Confirm removal? [y/N]: " ;;
    unmounting)      echo "==> Unmounting..." ;;
    unmounted)       echo "    Unmounted:" ;;
    already_unmnt)   echo "    Already unmounted:" ;;
    unmount_fail)    echo "    Failed to unmount:" ;;
    disabling)       echo "==> Disabling units..." ;;
    disabled)        echo "    Disabled:" ;;
    removing_units)  echo "==> Removing unit files..." ;;
    removing_creds)  echo "==> Removing credential files..." ;;
    removing_dirs)   echo "==> Removing mount directories..." ;;
    removed)         echo "    Removed:" ;;
    ignored_dir)     echo "    Ignored (not empty or non-existent):" ;;
    reloading)       echo "==> Reloading systemd..." ;;
    done)            echo "Done." ;;
    no_cifs)         echo "ERROR: cifs-utils not found. Please install it before continuing." ;;
    dep_checking)    echo "==> Checking dependencies..." ;;
    dep_ok)          echo "ok" ;;
    dep_missing)     echo "MISSING" ;;
    dep_opt)         echo "missing (optional)" ;;
    dep_all_ok)      echo "    All present." ;;
    dep_warn)        echo "WARNING: dependencies are missing:" ;;
    dep_no_pkgmgr)   echo "Could not recognise the package manager. Please install manually:" ;;
    dep_will_run)    echo "Command that will be run:" ;;
    dep_install_q)   echo "Install them now? [Y/n]: " ;;
    dep_refreshing)  echo "==> Refreshing the package list..." ;;
    dep_installing)  echo "==> Installing..." ;;
    dep_install_ok)  echo "    Installation finished." ;;
    dep_install_failed) echo "ERROR: installation failed. Please install manually:" ;;
    dep_still_missing) echo "WARNING: still missing:" ;;
    dep_no_sudo)     echo "ERROR: you are not root and sudo is not installed — nothing here will work." ;;
    dep_immutable)   echo "WARNING: immutable system — the installation only takes effect after a reboot." ;;
    dep_degraded)    echo "WARNING: without the essential ones, you can only list, edit and delete existing mounts." ;;
    dep_use_mountcifs) echo "mounting SMB shares (essential)" ;;
    dep_use_systemd) echo "generating and controlling the units (essential)" ;;
    dep_use_smbclient) echo "testing access and listing shares (automatic mode)" ;;
    dep_use_ip)      echo "scanning the network in automatic mode" ;;
    dep_use_tput)    echo "arrow-key navigable menus" ;;
    dep_use_nmblookup) echo "showing server names during the scan" ;;
    docker_found)    echo "==> Docker detected:" ;;
    docker_found2)   echo "    Mounts can be ordered ahead of it; the wizard asks when creating one." ;;
    docker_none)     echo "==> Docker not detected." ;;
    docker_none2)    echo "    With no Docker there is no container to order behind the mount. If you" ;;
    docker_none3)    echo "    install it later, come back via Edit a mount -> Dependent services." ;;
    docker_sec)      echo "==> Containers and this mount" ;;
    docker_why1)     echo "    If a container uses this mount as a bind mount from the host filesystem," ;;
    docker_why2)     echo "    it must start only after it — otherwise it comes up against an empty" ;;
    docker_why3)     echo "    directory and the files look like they vanished inside it." ;;
    docker_cost1)    echo "    In exchange, this comes to depend on the mount and will not start if it fails:" ;;
    docker_q)        echo "Does any container use this mount through the host filesystem? [y/N]: " ;;
    docker_absent1)  echo "    Docker not detected — no container to order." ;;
    rec_title)       echo "==> Three recommendations before you start:" ;;
    rec_dhcp)        echo "    1. If the server gets its IP over DHCP, reserve that IP on the router or" ;;
    rec_dhcp2)       echo "       mount by name. A changing IP breaks the mount silently on the next boot." ;;
    rec_names)       echo "    2. Share names without spaces or accents save you trouble later." ;;
    rec_names2)      echo "       The wizard handles them, but the local path ends up different from the" ;;
    rec_names3)      echo "       share name, and spaces get in the way in docker-compose and fstab." ;;
    rec_boot)        echo "    3. If the server boots slower than this machine, pick the \"wait\" boot" ;;
    rec_boot2)       echo "       mode and accept the server wait." ;;
    hint_ip1)        echo "    TIP: you are mounting by IP. If it comes from DHCP, reserve it on the" ;;
    hint_ip2)        echo "         router — otherwise the mount breaks when the address changes." ;;
    hint_name_q)     echo "Use the name instead of the IP? (survives an address change) [Y/n]: " ;;
    hint_name_using) echo "    Using:" ;;
    hint_netbios1)   echo "    NOTE: this name came from NetBIOS, which systemd cannot resolve. Keeping" ;;
    hint_netbios2)   echo "          the IP so that the boot-time server wait works." ;;
    ask_server)      echo "SMB server (hostname or IP): " ;;
    ask_share)       echo "Share name: " ;;
    ask_mount)       echo "Local mount point (e.g. $MOUNT_BASE/<name>): " ;;
    ask_user)        echo "SMB username: " ;;
    ask_pass)        echo "SMB password: " ;;
    ask_domain)      echo "Domain/Workgroup (press ENTER if not used): " ;;
    ask_smbver)      echo "SMB version (e.g. 3.0, 3.1.1, 2.1) [3.0]: " ;;
    mount_required)  echo "Mount point is required. Please enter a path." ;;
    server_required) echo "Server is required. Please enter a hostname or IP." ;;
    share_required)  echo "Share name is required — //server/ on its own cannot be mounted." ;;
    share_detected)  echo "Share detected in what you typed (ENTER accepts it):" ;;
    summary)         echo "==> Configuration summary:" ;;
    sum_server)      echo "    Server:      " ;;
    sum_mount)       echo "    Mount point: " ;;
    sum_unit)        echo "    Unit file:   " ;;
    sum_cred)        echo "    Credentials: " ;;
    sum_smbver)      echo "    SMB version: " ;;
    sum_domain)      echo "    Domain:      " ;;
    sum_nodomain)    echo "(none)" ;;
    proceed)         echo "Proceed? [y/N]: " ;;
    warn_nonempty)   echo "WARNING: directory already exists and contains files:" ;;
    warn_hidden)     echo "If you proceed, these files will be hidden while the share is mounted." ;;
    dir_choice)      echo "What would you like to do?" ;;
    dir_move_short)  echo "Move contents to a sibling folder with -local suffix and use the clean folder" ;;
    dir_proceed_short) echo "Proceed anyway (contents will be hidden while mounted)" ;;
    dir_abort_short) echo "Abort" ;;
    moving)          echo "==> Moving contents to sibling folder with -local suffix" ;;
    moved_to)        echo "    Contents moved to:" ;;
    warn_proceed)    echo "WARNING: proceeding. Contents will be hidden while mounted." ;;
    creating_mp)     echo "==> Creating mount point:" ;;
    creating_cred)   echo "==> Creating credential file:" ;;
    writing_cred)    echo "==> Writing credentials..." ;;
    generating)      echo "==> Generating systemd unit:" ;;
    validating)      echo "==> Validating unit..." ;;
    unit_error)      echo "ERROR: unit has problems. Aborting." ;;
    reloading_sd)    echo "==> Reloading systemd" ;;
    enabling)        echo "==> Enabling and mounting:" ;;
    unit_status)     echo "==> Unit status:" ;;
    mp_contents)     echo "==> Mount point contents:" ;;
    success)         echo "Done. Mount configured successfully." ;;
    remove_done)     echo "Done." ;;
    unit_exists)     echo "WARNING: a unit with this name already exists:" ;;
    overwrite_q)     echo "Overwrite existing unit? [y/N]: " ;;
    edit_choose_mount) echo "Choose which to edit [0/number]: " ;;
    edit_what)       echo "What do you want to edit?" ;;
    edit_opt_creds)  echo "Credentials (user/password/domain)" ;;
    edit_opt_smbver) echo "SMB version" ;;
    edit_choose_field) echo "Choose [0/1/2/3/4]: " ;;
    cred_not_found)  echo "Credential file not found:" ;;
    current_smbver)  echo "Current SMB version:" ;;
    remounting)      echo "==> Remounting:" ;;
    edit_done)       echo "Done. Edit complete." ;;
    preflight_check) echo "==> Testing share access:" ;;
    preflight_ok)    echo "    Access confirmed." ;;
    preflight_failed) echo "ERROR: could not access the share. Details:" ;;
    preflight_aborted) echo "Aborting before writing files. Fix the issue and try again." ;;
    preflight_skipped) echo "WARNING: smbclient not installed, skipping access test." ;;
    auth_failed_hint) echo "==> Authentication failed: credentials rejected by the server." ;;
    auth_retry_q)    echo "Re-enter user/password and try again? [Y/n]: " ;;
    auth_attempts_left) echo "Attempts remaining:" ;;
    auth_max_reached) echo "Maximum attempts reached. Aborting to avoid server lockout." ;;
    enable_failed)   echo "ERROR: mount failed to start. Status:" ;;
    rollback_q)      echo "Remove the just-created files (.mount and .cred)? [Y/n]: " ;;
    rollback_doing)  echo "==> Rolling back created files..." ;;
    rollback_done)   echo "    Rollback complete." ;;
    rollback_kept)   echo "    Files kept. Use the Delete option to clean up later." ;;
    boot_q)          echo "How should boot treat this mount?" ;;
    boot_opt_nowait) echo "Do not wait — boot continues and the mount comes up in the background (default)" ;;
    boot_opt_wait)   echo "Wait for the connection, but continue booting if it fails (recommended for servers)" ;;
    boot_opt_require) echo "Wait and require success — boot ends up degraded if the mount fails" ;;
    ask_boot_timeout) echo "Maximum time to wait at boot, in seconds [90]: " ;;
    boot_lbl)        echo "Boot" ;;
    sum_boot)        echo "    Boot:        " ;;
    boot_mode_nowait) echo "does not wait" ;;
    boot_mode_wait)  echo "waits (non-blocking)" ;;
    boot_mode_require) echo "waits (required)" ;;
    boot_warn_require) echo "WARNING: if the server is down, boot will wait for the full timeout and finish in a degraded state." ;;
    wait_online_check) echo "==> Checking whether the system waits for the network before finishing boot..." ;;
    wait_online_ok)  echo "    OK, already enabled:" ;;
    wait_online_off) echo "WARNING: service found but disabled. Without it network-online.target completes immediately and the mount is likely to fail at boot:" ;;
    wait_online_enable_q) echo "Enable it now? [Y/n]: " ;;
    wait_online_enabled) echo "    Enabled:" ;;
    wait_online_none) echo "WARNING: no wait-online service found (NetworkManager/systemd-networkd). The mount may be attempted before the network is ready." ;;
    deps_q)          echo "Services that must start only after this mount (e.g. docker.service; ENTER for none): " ;;
    deps_pick)       echo "Which services must start only after this mount?" ;;
    deps_hint)       echo "(SPACE toggles, ENTER confirms, ESC selects none)" ;;
    deps_other)      echo "Other — type names manually" ;;
    deps_chosen)     echo "    Chosen:" ;;
    deps_nothing)    echo "    No service chosen." ;;
    edit_opt_deps)   echo "Dependent services" ;;
    current_deps)    echo "Current dependent services:" ;;
    deps_none_now)   echo "(none)" ;;
    deps_updating)   echo "==> Updating service dependencies..." ;;
    auto_need_smbclient) echo "ERROR: automatic mode needs smbclient. Install it with: sudo apt install smbclient" ;;
    auto_no_net)     echo "WARNING: could not determine the local network. Enter the server manually." ;;
    auto_scanning)   echo "==> Scanning the network for SMB servers:" ;;
    auto_scan_wait)  echo "    (takes a few seconds)" ;;
    auto_wide_net)   echo "    WARNING: your network is larger than /24; scanning only your own IP range." ;;
    auto_found)      echo "    Servers found:" ;;
    auto_pick_host)  echo "Choose the server:" ;;
    auto_manual_host) echo "Type the address manually" ;;
    auto_listing)    echo "==> Listing shares on" ;;
    auto_shares_found) echo "    Shares found:" ;;
    auto_list_failed) echo "ERROR: could not list the shares. Details:" ;;
    auto_no_shares)  echo "ERROR: no disk share is visible with these credentials." ;;
    auto_pick_shares) echo "Which shares do you want to mount?" ;;
    auto_none_chosen) echo "No share chosen. Nothing to do." ;;
    auto_ask_base)   echo "Base directory for the mounts [$MOUNT_BASE]: " ;;
    auto_summary)    echo "==> Summary — mounts to create:" ;;
    auto_exists_mark) echo "ALREADY EXISTS" ;;
    auto_overwrite_q) echo "Overwrite the ones that already exist? (no = skip them) [y/N]: " ;;
    auto_skipping)   echo "    Skipping (already exists):" ;;
    auto_done)       echo "Done. Mounts configured:" ;;
    deps_writing)    echo "==> Creating service dependencies..." ;;
    deps_written)    echo "    Dependency created:" ;;
    deps_unknown)    echo "    WARNING: service not found, skipped:" ;;
    deps_removing)   echo "==> Removing service dependencies..." ;;
    edit_opt_boot)   echo "Boot behaviour" ;;
    current_boot)    echo "Current boot behaviour:" ;;
    wait_srv_hint1)  echo "mount.cifs does not keep retrying: if the server is not up yet it fails in" ;;
    wait_srv_hint2)  echo "milliseconds and the mount gives up — raising the timeout does not help." ;;
    wait_srv_hint3)  echo "The wizard can generate a service that waits for the server's SMB port to answer" ;;
    wait_srv_hint4)  echo "before mounting (useful when the NAS takes longer to boot than this machine)." ;;
    wait_srv_q)      echo "Wait for the server to become available before mounting? [Y/n]: " ;;
    ask_wait_timeout) echo "Maximum time to wait for the server, in seconds [600]: " ;;
    wait_srv_lbl)    echo "waits for server" ;;
    generating_wait) echo "==> Generating server-wait service:" ;;
    removing_wait)   echo "==> Removing server-wait services..." ;;
    wait_srv_none)   echo "(no server wait)" ;;
  esac
}

# ── Função principal de mensagens ────────────────────────────────────────────
msg() {
  if [[ "$LANG_CODE" == "pt" ]]; then
    msg_pt "$1"
  else
    msg_en "$1"
  fi
}

# ╔══════════════════════════════════════════════════════════════╗
# ║  DEPENDÊNCIAS / DEPENDENCIES                                 ║
# ╚══════════════════════════════════════════════════════════════╝

PKG_FAMILY=""
PKG_INSTALL=""
PKG_REFRESH=""
PKG_IMMUTABLE=0
DEP_MISSING_REQ=()
DEP_MISSING_OPT=()

detectar_gerenciador() {
  PKG_FAMILY=""; PKG_INSTALL=""; PKG_REFRESH=""; PKG_IMMUTABLE=0

  # Sistemas imutáveis primeiro: neles o apt/dnf comum não é o caminho.
  # Immutable systems first: on those the plain apt/dnf is not the way.
  if command -v rpm-ostree &>/dev/null; then
    PKG_FAMILY="fedora"; PKG_INSTALL="rpm-ostree install"; PKG_IMMUTABLE=1
    return 0
  fi

  if command -v apt-get &>/dev/null; then
    PKG_FAMILY="debian"; PKG_INSTALL="apt-get install -y"; PKG_REFRESH="apt-get update"
  elif command -v dnf &>/dev/null; then
    PKG_FAMILY="fedora"; PKG_INSTALL="dnf install -y"
  elif command -v yum &>/dev/null; then
    PKG_FAMILY="fedora"; PKG_INSTALL="yum install -y"
  elif command -v pacman &>/dev/null; then
    PKG_FAMILY="arch"; PKG_INSTALL="pacman -S --needed --noconfirm"
  elif command -v zypper &>/dev/null; then
    PKG_FAMILY="suse"; PKG_INSTALL="zypper install -y"
  elif command -v apk &>/dev/null; then
    PKG_FAMILY="alpine"; PKG_INSTALL="apk add"
  fi
}

# pacote_de <comando> -> nome do pacote na família detectada, ou vazio
pacote_de() {
  case "$1" in
    mount.cifs) echo "cifs-utils" ;;
    smbclient)
      case "$PKG_FAMILY" in
        fedora|suse|alpine) echo "samba-client" ;;
        *)                  echo "smbclient" ;;
      esac ;;
    nmblookup)
      case "$PKG_FAMILY" in
        debian)        echo "samba-common-bin" ;;
        fedora|alpine) echo "samba-common-tools" ;;
        suse)          echo "samba-client" ;;
        *)             echo "smbclient" ;;
      esac ;;
    tput)
      case "$PKG_FAMILY" in
        debian) echo "ncurses-bin" ;;
        suse)   echo "ncurses-utils" ;;
        *)      echo "ncurses" ;;
      esac ;;
    ip)
      case "$PKG_FAMILY" in
        fedora) echo "iproute" ;;
        *)      echo "iproute2" ;;
      esac ;;
    systemctl|systemd-escape) echo "systemd" ;;
    *) echo "" ;;
  esac
}

# verificar_dependencias -> 0 se nada falta (ou tudo foi instalado), 1 caso contrário
# Roda uma vez, antes do menu: é melhor avisar de uma vez do que descobrir no
# meio de uma criação, com arquivos já gravados.
# Runs once, before the menu: better to report everything up front than to find
# out mid-creation, with files already written.
verificar_dependencias() {
  local linha cmd req desc pkg q mark
  DEP_MISSING_REQ=(); DEP_MISSING_OPT=()
  detectar_gerenciador

  echo
  msg dep_checking; echo

  for linha in \
    "mount.cifs:1:dep_use_mountcifs" \
    "systemctl:1:dep_use_systemd" \
    "systemd-escape:1:dep_use_systemd" \
    "smbclient:0:dep_use_smbclient" \
    "ip:0:dep_use_ip" \
    "tput:0:dep_use_tput" \
    "nmblookup:0:dep_use_nmblookup"
  do
    cmd="${linha%%:*}"
    req="${linha#*:}"; req="${req%%:*}"
    desc="${linha##*:}"
    if command -v "$cmd" &>/dev/null; then
      mark="$(msg dep_ok)"
    elif (( req == 1 )); then
      mark="$(msg dep_missing)"
      DEP_MISSING_REQ+=("$cmd")
    else
      mark="$(msg dep_opt)"
      DEP_MISSING_OPT+=("$cmd")
    fi
    printf '    %-18s %-16s %s\n' "$mark" "$cmd" "$(msg "$desc")"
  done

  if [[ "$(id -u)" != "0" ]] && ! command -v sudo &>/dev/null; then
    echo
    msg dep_no_sudo; echo
  fi

  local faltam=(
    ${DEP_MISSING_REQ[@]+"${DEP_MISSING_REQ[@]}"}
    ${DEP_MISSING_OPT[@]+"${DEP_MISSING_OPT[@]}"}
  )
  if (( ${#faltam[@]} == 0 )); then
    msg dep_all_ok; echo
    return 0
  fi

  echo
  echo "$(msg dep_warn) ${faltam[*]}"

  # Comandos distintos podem vir do mesmo pacote; não repetir.
  # Different commands can come from one package; do not repeat it.
  local pkgs=()
  for cmd in "${faltam[@]}"; do
    pkg="$(pacote_de "$cmd")"
    [[ -n "$pkg" ]] || continue
    for q in ${pkgs[@]+"${pkgs[@]}"}; do
      [[ "$q" == "$pkg" ]] && continue 2
    done
    pkgs+=("$pkg")
  done

  if [[ -z "$PKG_INSTALL" ]] || (( ${#pkgs[@]} == 0 )); then
    # Sem família conhecida, pacote_de chutaria nomes Debian; listar os comandos,
    # que é o que se sabe de verdade.
    # With no known family, pacote_de would guess Debian names; list the commands
    # instead, which is what is actually known.
    echo
    msg dep_no_pkgmgr; echo
    echo "    ${faltam[*]}"
    (( ${#DEP_MISSING_REQ[@]} > 0 )) && { echo; msg dep_degraded; echo; }
    return 1
  fi

  local cmdline=() words=()
  [[ "$(id -u)" != "0" ]] && cmdline+=(sudo)
  read -r -a words <<< "$PKG_INSTALL"
  cmdline+=("${words[@]}" "${pkgs[@]}")

  echo
  (( PKG_IMMUTABLE == 1 )) && { msg dep_immutable; echo; }
  msg dep_will_run; echo
  echo "    ${cmdline[*]}"
  echo
  local ans=""
  read -rp "$(msg dep_install_q)" ans
  ans="${ans:-y}"
  if [[ "$ans" != "y" && "$ans" != "Y" ]]; then
    (( ${#DEP_MISSING_REQ[@]} > 0 )) && { echo; msg dep_degraded; echo; }
    return 1
  fi

  # Cache velho de apt faz o install falhar com 404; atualizar antes.
  # A stale apt cache makes install fail with 404; refresh first.
  if [[ -n "$PKG_REFRESH" ]]; then
    local refresh=() rwords=()
    [[ "$(id -u)" != "0" ]] && refresh+=(sudo)
    read -r -a rwords <<< "$PKG_REFRESH"
    refresh+=("${rwords[@]}")
    echo
    msg dep_refreshing; echo
    "${refresh[@]}" || true
  fi

  echo
  msg dep_installing; echo
  if ! "${cmdline[@]}"; then
    echo
    msg dep_install_failed; echo
    echo "    ${cmdline[*]}"
    (( ${#DEP_MISSING_REQ[@]} > 0 )) && { echo; msg dep_degraded; echo; }
    return 1
  fi

  local still=()
  for cmd in "${faltam[@]}"; do
    command -v "$cmd" &>/dev/null || still+=("$cmd")
  done
  if (( ${#still[@]} == 0 )); then
    echo
    msg dep_install_ok; echo
    return 0
  fi

  echo
  echo "$(msg dep_still_missing) ${still[*]}"
  (( PKG_IMMUTABLE == 1 )) && { msg dep_immutable; echo; }
  return 1
}

# ╔══════════════════════════════════════════════════════════════╗
# ║  RECOMENDAÇÕES / RECOMMENDATIONS                             ║
# ╚══════════════════════════════════════════════════════════════╝

mostrar_recomendacoes() {
  echo
  msg rec_title;  echo
  msg rec_dhcp
  msg rec_dhcp2
  msg rec_names
  msg rec_names2
  msg rec_names3
  msg rec_boot
  msg rec_boot2
}

# e_ipv4 <string> -> 0 se é um literal IPv4
e_ipv4() {
  [[ "$1" =~ ^[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}\.[0-9]{1,3}$ ]]
}

# dica_endereco <servidor>
# Montar por IP fixo é ótimo; por IP de DHCP é uma bomba de efeito retardado.
# Mounting by a reserved IP is fine; by a DHCP IP it is a delayed-action bomb.
dica_endereco() {
  e_ipv4 "$1" || return 0
  echo
  msg hint_ip1
  msg hint_ip2
}

# ╔══════════════════════════════════════════════════════════════╗
# ║  DETECÇÃO DE SISTEMA IMUTÁVEL                                ║
# ╚══════════════════════════════════════════════════════════════╝

detect_mountbase() {
  local real_user="${SUDO_USER:-${USER:-$(id -un)}}"
  if findmnt -n -o OPTIONS / 2>/dev/null | grep -qE '(^|,)ro(,|$)'; then
    echo "/home/$real_user/mnt"
  else
    echo "/mnt"
  fi
}

MOUNT_BASE="$(detect_mountbase)"

# ╔══════════════════════════════════════════════════════════════╗
# ║  MENU NAVEGÁVEL POR SETAS / ARROW-KEY MENU                   ║
# ╚══════════════════════════════════════════════════════════════╝

# Garante cursor restaurado se o script terminar com tput civis ativo.
# Só emite o escape em terminal real — evita lixo quando stdout é pipe.
trap '[ -t 1 ] && tput cnorm 2>/dev/null || true' EXIT

# menu_select <label1> <label2> ...
# Sets globals: SELECTED_INDEX (1-based, 0 if cancelled), SELECTED_LABEL
# Navigation: ↑/↓ + ENTER; digits 1-9 jump-and-confirm; ESC or q cancels.
# Falls back to numbered prompt when stdin/stdout is not a TTY.
SELECTED_INDEX=0
SELECTED_LABEL=""
menu_select() {
  local options=("$@")
  local n=${#options[@]}
  local selected=0
  local key="" rest="" i

  SELECTED_INDEX=0
  SELECTED_LABEL=""
  (( n == 0 )) && return

  if [[ ! -t 0 || ! -t 1 ]]; then
    for i in "${!options[@]}"; do
      echo "  $((i+1))) ${options[$i]}"
    done
    local choice=""
    read -r choice || true
    if [[ "$choice" =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= n )); then
      SELECTED_INDEX=$choice
      SELECTED_LABEL="${options[$((choice-1))]}"
    fi
    return
  fi

  _menu_render() {
    local idx
    for idx in "${!options[@]}"; do
      tput el 2>/dev/null || true
      if (( idx == selected )); then
        printf "\e[7m  > %d) %s  \e[0m\n" "$((idx+1))" "${options[$idx]}"
      else
        printf "    %d) %s\n" "$((idx+1))" "${options[$idx]}"
      fi
    done
  }

  tput civis 2>/dev/null || true
  _menu_render

  while true; do
    IFS= read -rsn1 key || break
    case "$key" in
      $'\e')
        rest=""
        read -rsn2 -t 0.01 rest 2>/dev/null || true
        case "$rest" in
          '[A')
            if (( selected > 0 )); then selected=$((selected-1)); fi
            ;;
          '[B')
            if (( selected < n - 1 )); then selected=$((selected+1)); fi
            ;;
          *)
            tput cnorm 2>/dev/null || true
            return
            ;;
        esac
        ;;
      '')
        SELECTED_INDEX=$((selected + 1))
        SELECTED_LABEL="${options[$selected]}"
        tput cnorm 2>/dev/null || true
        return
        ;;
      [1-9])
        if (( key <= n )); then
          selected=$((key - 1))
          SELECTED_INDEX=$((selected + 1))
          SELECTED_LABEL="${options[$selected]}"
          tput cuu "$n" 2>/dev/null || true
          _menu_render
          tput cnorm 2>/dev/null || true
          return
        fi
        ;;
      q|Q)
        tput cnorm 2>/dev/null || true
        return
        ;;
    esac

    tput cuu "$n" 2>/dev/null || true
    _menu_render
  done

  tput cnorm 2>/dev/null || true
}

# menu_multiselect <label1> <label2> ...
# Sets globals: SELECTED_INDEXES (array of 1-based indexes, empty if none)
# Navigation: ↑/↓ move, SPACE toggles, digits 1-9 toggle, ENTER confirms,
# ESC / q cancels (leaving the selection empty).
# Falls back to a numbered prompt accepting several numbers when not a TTY.
SELECTED_INDEXES=()
MULTISELECT_PRESELECTED=""
menu_multiselect() {
  local options=("$@")
  local n=${#options[@]}
  local cursor=0
  local marks=() key="" rest="" i

  SELECTED_INDEXES=()
  (( n == 0 )) && return

  # MULTISELECT_PRESELECTED: rótulos já marcados ao abrir o menu.
  # MULTISELECT_PRESELECTED: labels that start out checked.
  local pre
  for ((i = 0; i < n; i++)); do
    marks[i]=0
    for pre in ${MULTISELECT_PRESELECTED:-}; do
      if [[ "$pre" == "${options[$i]}" ]]; then marks[i]=1; break; fi
    done
  done

  if [[ ! -t 0 || ! -t 1 ]]; then
    for i in "${!options[@]}"; do
      echo "  $((i+1))) ${options[$i]}"
    done
    local line=""
    read -r line || true
    for i in $line; do
      if [[ "$i" =~ ^[0-9]+$ ]] && (( i >= 1 && i <= n )); then
        SELECTED_INDEXES+=("$i")
      fi
    done
    return
  fi

  _multi_render() {
    local idx box
    for idx in "${!options[@]}"; do
      tput el 2>/dev/null || true
      if (( marks[idx] == 1 )); then box="[x]"; else box="[ ]"; fi
      if (( idx == cursor )); then
        printf "\e[7m  > %s %d) %s  \e[0m\n" "$box" "$((idx+1))" "${options[$idx]}"
      else
        printf "    %s %d) %s\n" "$box" "$((idx+1))" "${options[$idx]}"
      fi
    done
  }

  tput civis 2>/dev/null || true
  _multi_render

  while true; do
    IFS= read -rsn1 key || break
    case "$key" in
      $'\e')
        rest=""
        read -rsn2 -t 0.01 rest 2>/dev/null || true
        case "$rest" in
          '[A') (( cursor > 0 )) && cursor=$((cursor - 1)) ;;
          '[B') (( cursor < n - 1 )) && cursor=$((cursor + 1)) ;;
          *)
            SELECTED_INDEXES=()
            tput cnorm 2>/dev/null || true
            return
            ;;
        esac
        ;;
      ' ')
        if (( marks[cursor] == 1 )); then marks[cursor]=0; else marks[cursor]=1; fi
        ;;
      [1-9])
        if (( key <= n )); then
          cursor=$((key - 1))
          if (( marks[cursor] == 1 )); then marks[cursor]=0; else marks[cursor]=1; fi
        fi
        ;;
      '')
        for i in "${!options[@]}"; do
          (( marks[i] == 1 )) && SELECTED_INDEXES+=("$((i+1))")
        done
        tput cnorm 2>/dev/null || true
        return
        ;;
      q|Q)
        SELECTED_INDEXES=()
        tput cnorm 2>/dev/null || true
        return
        ;;
    esac

    tput cuu "$n" 2>/dev/null || true
    _multi_render
  done

  tput cnorm 2>/dev/null || true
}

# ╔══════════════════════════════════════════════════════════════╗
# ║  FUNÇÕES AUXILIARES                                          ║
# ╚══════════════════════════════════════════════════════════════╝

coletar_montagens() {
  UNIT_FILES=()
  WHATS=()
  WHERES=()
  CREDS=()
  BOOTS=()
  WAITS=()

  for unit_file in "$UNIT_DIR"/*.mount; do
    [[ -f "$unit_file" ]] || continue
    grep -q 'Type=cifs' "$unit_file" 2>/dev/null || continue
    UNIT_FILES+=("$unit_file")
    WHATS+=("$(grep -m1 '^What=' "$unit_file" | cut -d= -f2-)")
    WHERES+=("$(grep -m1 '^Where=' "$unit_file" | cut -d= -f2-)")
    CREDS+=("$(grep -m1 'credentials=' "$unit_file" | grep -o 'credentials=[^ ,]*' | cut -d= -f2- || true)")
    BOOTS+=("$(unit_boot_mode "$unit_file")")
    WAITS+=("$(unit_wait_unit "$unit_file")")
  done
}

status_unidade() {
  local s
  s="$(systemctl is-active "$1" 2>/dev/null || true)"
  case "$s" in
    active)   msg status_active ;;
    failed)   msg status_failed ;;
    inactive) msg status_inactive ;;
    *)        msg status_unknown ;;
  esac
}

# ╔══════════════════════════════════════════════════════════════╗
# ║  COMPORTAMENTO NO BOOT / BOOT BEHAVIOUR                      ║
# ╚══════════════════════════════════════════════════════════════╝
#
# Modo 1 - não espera: nofail + WantedBy=multi-user.target.
#          O boot nunca aguarda a montagem.
# Modo 2 - espera sem bloquear: nofail + Before/WantedBy=remote-fs.target.
#          O boot aguarda a tentativa até TimeoutSec; falha não degrada o boot.
# Modo 3 - espera e exige: sem nofail + Before/RequiredBy=remote-fs.target.
#          O boot aguarda; se a montagem falhar, remote-fs.target falha junto.
#
# Mode 1 - do not wait: nofail + WantedBy=multi-user.target.
# Mode 2 - wait, non-blocking: nofail + Before/WantedBy=remote-fs.target.
# Mode 3 - wait and require: no nofail + Before/RequiredBy=remote-fs.target.

# unit_boot_mode <unit_file> -> 1 | 2 | 3
unit_boot_mode() {
  local f="$1"
  if grep -q '^RequiredBy=remote-fs.target' "$f" 2>/dev/null; then
    echo 3
  elif grep -q '^WantedBy=remote-fs.target' "$f" 2>/dev/null; then
    echo 2
  else
    echo 1
  fi
}

# boot_mode_label <mode> [wait_unit]
boot_mode_label() {
  local label
  case "$1" in
    2) label="$(msg boot_mode_wait)" ;;
    3) label="$(msg boot_mode_require)" ;;
    *) label="$(msg boot_mode_nowait)" ;;
  esac
  if [[ -n "${2:-}" ]]; then
    printf '%s + %s\n' "$label" "$(msg wait_srv_lbl)"
  else
    printf '%s\n' "$label"
  fi
}

# Sem um serviço wait-online habilitado, network-online.target é atingido de
# imediato e a montagem no boot falha mesmo com Requires=network-online.target.
# Without an enabled wait-online service, network-online.target is reached
# immediately and the boot-time mount fails despite Requires=network-online.target.
verificar_wait_online() {
  local svc="" s state

  msg wait_online_check; echo
  for s in NetworkManager-wait-online.service \
           systemd-networkd-wait-online.service \
           ifupdown-wait-online.service; do
    if systemctl cat "$s" &>/dev/null; then svc="$s"; break; fi
  done

  # remote-fs.target precisa estar no boot para que a espera aconteça.
  # remote-fs.target must be part of the boot transaction for the wait to happen.
  sudo systemctl enable remote-fs.target &>/dev/null || true

  if [[ -z "$svc" ]]; then
    msg wait_online_none; echo
    return
  fi

  state="$(systemctl is-enabled "$svc" 2>/dev/null || true)"
  case "$state" in
    enabled|enabled-runtime|static|indirect)
      echo "$(msg wait_online_ok) $svc"
      return
      ;;
  esac

  echo "$(msg wait_online_off) $svc"
  local ans=""
  read -rp "$(msg wait_online_enable_q)" ans
  ans="${ans:-y}"
  if [[ "$ans" == "y" || "$ans" == "Y" ]]; then
    if sudo systemctl enable "$svc" &>/dev/null; then
      echo "$(msg wait_online_enabled) $svc"
    fi
  fi
}

# gerar_unidade <unit_file> <desc> <what> <where> <base_opts> <mode> <timeout> [wait_unit]
# base_opts nunca deve conter nofail; a função adiciona conforme o modo.
# base_opts must never contain nofail; the function adds it per mode.
gerar_unidade() {
  local unit_file="$1" desc="$2" what="$3" where="$4" opts="$5" mode="$6" tmo="$7"
  local wait_unit="${8:-}"
  local install_line=""
  local deps="Requires=network-online.target
After=network-online.target"

  # Requires= faz a montagem desistir se a espera estourar o prazo, em vez de
  # tentar montar contra um servidor que sabidamente não respondeu.
  # Requires= makes the mount give up if the wait hits its deadline, instead of
  # mounting against a server we already know did not answer.
  if [[ -n "$wait_unit" ]]; then
    deps="${deps}
Requires=$wait_unit
After=$wait_unit"
  fi

  case "$mode" in
    2)
      opts="${opts},nofail"
      deps="${deps}
Before=remote-fs.target"
      install_line="WantedBy=remote-fs.target"
      ;;
    3)
      deps="${deps}
Before=remote-fs.target"
      install_line="RequiredBy=remote-fs.target"
      ;;
    *)
      opts="${opts},nofail"
      install_line="WantedBy=multi-user.target"
      ;;
  esac

  sudo tee "$unit_file" > /dev/null <<EOF
[Unit]
Description=$desc
${deps}

[Mount]
What=$what
Where=$where
Type=cifs
Options=$opts
TimeoutSec=$tmo

[Install]
$install_line
EOF
  sudo chown root:root "$unit_file"
  sudo chmod 644 "$unit_file"
}

# ── Espera pelo servidor / server wait ───────────────────────────────────────
#
# O mount.cifs não tem retentativa: contra um servidor que ainda não subiu ele
# retorna erro em milissegundos, então TimeoutSec= alto não resolve nada. Este
# serviço auxiliar sonda a porta SMB até o servidor responder e só então a
# montagem é tentada.
#
# mount.cifs has no retry logic: against a server that is not up yet it errors
# out in milliseconds, so a large TimeoutSec= buys nothing. This helper service
# polls the SMB port until the server answers, and only then is the mount tried.

WAIT_PREFIX="smb-wizard-wait-"
WAIT_PORT=445
WAIT_INTERVAL=5

# wait_unit_name <escaped_unit_name>
wait_unit_name() {
  echo "${WAIT_PREFIX}$1.service"
}

# unit_wait_unit <unit_file> -> nome do serviço de espera, ou vazio
unit_wait_unit() {
  grep -m1 -oE "^Requires=${WAIT_PREFIX}[^ ]+\\.service" "$1" 2>/dev/null | cut -d= -f2- || true
}

# gerar_unidade_espera <escaped_unit_name> <server> <mountpoint> <deadline>
gerar_unidade_espera() {
  local esc="$1" server="$2" where="$3" deadline="$4"
  local file="$UNIT_DIR/$(wait_unit_name "$esc")"

  # /dev/tcp é builtin do bash: sem dependência extra no sistema alvo.
  # O timeout externo evita travar no connect quando não há rota até o host.
  # /dev/tcp is a bash builtin: no extra dependency on the target system.
  # The outer timeout avoids hanging on connect when there is no route to host.
  sudo tee "$file" > /dev/null <<EOF
[Unit]
Description=Wait for SMB server $server before mounting $where
Requires=network-online.target
After=network-online.target

[Service]
Type=oneshot
RemainAfterExit=yes
TimeoutStartSec=$deadline
ExecStart=/bin/bash -c 'until timeout 3 bash -c "exec 3<>/dev/tcp/$server/$WAIT_PORT" 2>/dev/null; do sleep $WAIT_INTERVAL; done; sleep 3'
EOF
  sudo chown root:root "$file"
  sudo chmod 644 "$file"
  echo "$file"
}

# remover_unidade_espera <escaped_unit_name>
remover_unidade_espera() {
  local esc="$1" name file
  name="$(wait_unit_name "$esc")"
  file="$UNIT_DIR/$name"
  [[ -f "$file" ]] || return 0
  sudo systemctl disable --now "$name" &>/dev/null || true
  sudo rm -f "$file"
  echo "$(msg removed) $file"
}

# Descobre serviços que plausivelmente consomem o compartilhamento. Só entram os
# que existem de fato nesta máquina; instâncias de template (docker-compose@x)
# são preferíveis ao docker.service inteiro, porque reiniciar aquele derruba
# todos os contêineres.
# Discovers services that plausibly consume the share. Only ones that actually
# exist here are offered; template instances (docker-compose@x) are preferable
# to docker.service as a whole, since restarting that takes down every container.
detectar_servicos() {
  DEP_CANDIDATES=()
  local svc seen

  for svc in docker.service podman.service \
             home-assistant.service hass.service \
             jellyfin.service plexmediaserver.service emby-server.service; do
    systemctl cat "$svc" &>/dev/null && DEP_CANDIDATES+=("$svc")
  done

  # Instâncias de templates (docker-compose@midia.service etc), carregadas ou
  # apenas habilitadas. O template puro (nome terminado em @.service) não pode
  # ser iniciado, então fica de fora.
  while read -r svc; do
    [[ -n "$svc" ]] || continue
    [[ "$svc" == *@.service ]] && continue
    for seen in ${DEP_CANDIDATES[@]+"${DEP_CANDIDATES[@]}"}; do
      [[ "$seen" == "$svc" ]] && continue 2
    done
    DEP_CANDIDATES+=("$svc")
  done < <(
    {
      systemctl list-units --all --no-legend --plain --type=service \
        'docker-compose@*.service' 'compose@*.service' 'podman-compose@*.service' \
        'home-assistant@*.service' 2>/dev/null
      systemctl list-unit-files --no-legend \
        'docker-compose@*.service' 'compose@*.service' 'podman-compose@*.service' \
        'home-assistant@*.service' 2>/dev/null
    } | awk '{print $1}' | sort -u
  )
}

# escolher_dependencias [servicos_atuais] -> DEP_SERVICES (separado por espaços)
escolher_dependencias() {
  local current="${1:-}"
  DEP_SERVICES=""
  local idx other=0 extra="" svc seen

  detectar_servicos

  # Serviços já configurados que a varredura não reconhece (digitados à mão numa
  # execução anterior) precisam aparecer, senão editar apagaria a escolha.
  # Already-configured services the scan does not know about (typed by hand in an
  # earlier run) must still show, otherwise editing would silently drop them.
  for svc in $current; do
    for seen in ${DEP_CANDIDATES[@]+"${DEP_CANDIDATES[@]}"}; do
      [[ "$seen" == "$svc" ]] && continue 2
    done
    DEP_CANDIDATES+=("$svc")
  done

  # Nada reconhecido nesta máquina: cai no campo livre de sempre.
  # Nothing recognised here: fall back to the plain free-text field.
  if (( ${#DEP_CANDIDATES[@]} == 0 )); then
    read -rp "$(msg deps_q)" DEP_SERVICES
    return
  fi

  echo
  msg deps_pick; echo
  msg deps_hint; echo
  echo

  local labels=("${DEP_CANDIDATES[@]}")
  labels+=("$(msg deps_other)")
  MULTISELECT_PRESELECTED="$current"
  menu_multiselect "${labels[@]}"
  MULTISELECT_PRESELECTED=""

  for idx in ${SELECTED_INDEXES[@]+"${SELECTED_INDEXES[@]}"}; do
    if (( idx == ${#labels[@]} )); then
      other=1
    else
      DEP_SERVICES="$DEP_SERVICES ${DEP_CANDIDATES[$((idx-1))]}"
    fi
  done

  if (( other == 1 )); then
    echo
    read -rp "$(msg deps_q)" extra
    [[ -n "$extra" ]] && DEP_SERVICES="$DEP_SERVICES $extra"
  fi

  DEP_SERVICES="${DEP_SERVICES# }"

  echo
  if [[ -n "$DEP_SERVICES" ]]; then
    echo "$(msg deps_chosen) $DEP_SERVICES"
  else
    msg deps_nothing; echo
  fi
}

# detectar_docker -> define DOCKER_UNIT com o runtime de contêiner encontrado
# Ordenar o docker.service atrás da montagem já cobre os projetos compose, que
# se ordenam depois dele. E ordenação não reinicia nada: RequiresMountsFor só
# diz "depois de", então mirar o serviço inteiro aqui não tem custo.
# Ordering docker.service behind the mount already covers compose projects,
# which order themselves after it. And ordering restarts nothing:
# RequiresMountsFor only says "after", so aiming at the whole service is free.
DOCKER_UNIT=""
detectar_docker() {
  DOCKER_UNIT=""
  local u
  for u in docker.service podman.service; do
    if systemctl cat "$u" &>/dev/null; then
      DOCKER_UNIT="$u"
      return 0
    fi
  done
  return 1
}

# relatar_docker: uma linha no início, informativa
relatar_docker() {
  echo
  if detectar_docker; then
    echo "$(msg docker_found) $DOCKER_UNIT"
    msg docker_found2
  else
    msg docker_none
    msg docker_none2
    msg docker_none3
  fi
}

# perguntar_dependencias_simples -> DEP_SERVICES
# Versão resumida para o modo automático: uma pergunta só, em vez do menu.
# Condensed version for the automatic mode: one question instead of the menu.
perguntar_dependencias_simples() {
  DEP_SERVICES=""
  detectar_docker || true

  if [[ -z "$DOCKER_UNIT" ]]; then
    echo
    msg docker_absent1
    # Sem Docker ainda pode haver outro serviço consumindo o share.
    # With no Docker there may still be another service consuming the share.
    escolher_dependencias
    return
  fi

  echo
  msg docker_sec
  echo
  msg docker_why1
  msg docker_why2
  msg docker_why3
  echo
  msg docker_cost1
  echo "        $DOCKER_UNIT"
  echo
  local ans=""
  read -rp "$(msg docker_q)" ans
  ans="${ans:-n}"
  if [[ "$ans" == "y" || "$ans" == "Y" ]]; then
    DEP_SERVICES="$DOCKER_UNIT"
    echo
    echo "$(msg deps_chosen) $DEP_SERVICES"
  else
    echo
    msg deps_nothing
  fi
}

# aplicar_dependencias <escaped_unit_name> <mountpoint> <service...>
# Escreve um drop-in RequiresMountsFor para cada serviço, de modo que ele só
# inicie depois que a montagem estiver ativa.
# Writes a RequiresMountsFor drop-in per service so it only starts once the
# mount is up.
aplicar_dependencias() {
  local esc="$1" where="$2"
  shift 2
  local svc dropin_dir dropin

  msg deps_writing; echo
  for svc in "$@"; do
    [[ -n "$svc" ]] || continue
    [[ "$svc" == *.* ]] || svc="${svc}.service"
    if ! systemctl cat "$svc" &>/dev/null; then
      echo "$(msg deps_unknown) $svc"
      continue
    fi
    dropin_dir="$UNIT_DIR/${svc}.d"
    dropin="$dropin_dir/10-smb-wizard-${esc}.conf"
    sudo mkdir -p "$dropin_dir"
    printf '[Unit]\nRequiresMountsFor=%s\n' "$where" | sudo tee "$dropin" > /dev/null
    sudo chmod 644 "$dropin"
    echo "$(msg deps_written) $dropin"
  done
}

# validar_unidade <unit_file>
# O systemd-analyze carrega toda a árvore de dependências, então avisos sobre
# unidades de terceiros (CasaOS, Docker...) aparecem junto e assustam à toa.
# Em caso de sucesso, mostra só o que fala da nossa unidade; se falhar, mostra tudo.
# systemd-analyze loads the whole dependency tree, so warnings about unrelated
# units (CasaOS, Docker...) come along and look alarming. On success show only
# what mentions our own unit; on failure show everything.
validar_unidade() {
  local unit_file="$1" out="" rc=0 name
  name="$(basename "$unit_file")"

  out="$(systemd-analyze verify "$unit_file" 2>&1)" || rc=$?

  if (( rc != 0 )); then
    [[ -n "$out" ]] && echo "$out"
    return 1
  fi

  [[ -n "$out" ]] && grep -F "$name" <<< "$out" || true
  return 0
}

# listar_dependencias <escaped_unit_name> -> serviços já configurados
listar_dependencias() {
  local esc="$1" dropin dir out=""
  for dropin in "$UNIT_DIR"/*.d/10-smb-wizard-"${esc}".conf; do
    [[ -f "$dropin" ]] || continue
    dir="$(basename "$(dirname "$dropin")")"
    out="$out ${dir%.d}"
  done
  echo "${out# }"
}

# remover_dependencias <escaped_unit_name>
remover_dependencias() {
  local esc="$1" dropin dropin_dir
  for dropin in "$UNIT_DIR"/*.d/10-smb-wizard-"${esc}".conf; do
    [[ -f "$dropin" ]] || continue
    dropin_dir="$(dirname "$dropin")"
    sudo rm -f "$dropin"
    echo "$(msg removed) $dropin"
    sudo rmdir "$dropin_dir" 2>/dev/null || true
  done
}

# ╔══════════════════════════════════════════════════════════════╗
# ║  1. LISTAR MONTAGENS                                         ║
# ╚══════════════════════════════════════════════════════════════╝

listar_montagens() {
  coletar_montagens
  echo

  if [[ ${#UNIT_FILES[@]} -eq 0 ]]; then
    msg no_mounts; echo
    return
  fi

  msg mounts_found; echo
  echo
  for i in "${!UNIT_FILES[@]}"; do
    UNIT_NAME="$(basename "${UNIT_FILES[$i]}")"
    echo "  $((i+1))) $UNIT_NAME"
    echo "       $(msg server_lbl):    ${WHATS[$i]}"
    echo "       $(msg mount_lbl):    ${WHERES[$i]}"
    echo "       $(msg status_lbl):      $(status_unidade "$UNIT_NAME")"
    echo "       $(msg boot_lbl):        $(boot_mode_label "${BOOTS[$i]}" "${WAITS[$i]}")"
    echo "       $(msg cred_lbl): ${CREDS[$i]:-$(msg cred_undef)}"
    echo
  done
}

# ╔══════════════════════════════════════════════════════════════╗
# ║  PERGUNTAS DE BOOT / BOOT QUESTIONS                          ║
# ╚══════════════════════════════════════════════════════════════╝

# perguntar_opcoes_boot -> BOOT_MODE, MOUNT_TIMEOUT, WAIT_DEADLINE, DEP_SERVICES
# Compartilhado pelo modo manual e pelo automático, para os dois não divergirem.
# Shared by the manual and automatic modes so the two cannot drift apart.
# perguntar_opcoes_boot [manual|auto]
perguntar_opcoes_boot() {
  local fluxo="${1:-manual}"
  echo
  msg boot_q; echo
  menu_select \
    "$(msg boot_opt_nowait)" \
    "$(msg boot_opt_wait)" \
    "$(msg boot_opt_require)"
  BOOT_MODE="$SELECTED_INDEX"
  (( BOOT_MODE >= 1 && BOOT_MODE <= 3 )) || BOOT_MODE=1

  MOUNT_TIMEOUT=30
  DEP_SERVICES=""
  WAIT_DEADLINE=0
  (( BOOT_MODE > 1 )) || return 0

  (( BOOT_MODE == 3 )) && { echo; msg boot_warn_require; echo; }
  echo
  read -rp "$(msg ask_boot_timeout)" MOUNT_TIMEOUT
  MOUNT_TIMEOUT="${MOUNT_TIMEOUT:-90}"
  [[ "$MOUNT_TIMEOUT" =~ ^[0-9]+$ ]] || MOUNT_TIMEOUT=90

  echo
  msg wait_srv_hint1
  msg wait_srv_hint2
  msg wait_srv_hint3
  msg wait_srv_hint4
  echo
  local ans=""
  read -rp "$(msg wait_srv_q)" ans
  ans="${ans:-y}"
  if [[ "$ans" == "y" || "$ans" == "Y" ]]; then
    read -rp "$(msg ask_wait_timeout)" WAIT_DEADLINE
    WAIT_DEADLINE="${WAIT_DEADLINE:-600}"
    [[ "$WAIT_DEADLINE" =~ ^[0-9]+$ ]] && (( WAIT_DEADLINE > 0 )) || WAIT_DEADLINE=600
  fi

  if [[ "$fluxo" == "auto" ]]; then
    perguntar_dependencias_simples
  else
    escolher_dependencias
  fi
}

# resumo_boot -> uma linha descrevendo o modo de boot escolhido
resumo_boot() {
  if (( WAIT_DEADLINE > 0 )); then
    echo "$(boot_mode_label "$BOOT_MODE") + $(msg wait_srv_lbl) (${WAIT_DEADLINE}s), TimeoutSec=${MOUNT_TIMEOUT}s"
  else
    echo "$(boot_mode_label "$BOOT_MODE") (TimeoutSec=${MOUNT_TIMEOUT}s)"
  fi
}

# unidade_de <mountpoint> -> caminho do arquivo .mount correspondente
unidade_de() {
  echo "$UNIT_DIR/$(systemd-escape --path "$1").mount"
}

# ╔══════════════════════════════════════════════════════════════╗
# ║  GRAVAÇÃO DE UMA MONTAGEM / PROVISION ONE MOUNT              ║
# ╚══════════════════════════════════════════════════════════════╝

# provisionar_montagem <server> <share> <mountpoint> <user> <pass> <domain> \
#                      <smbver> <boot_mode> <mount_timeout> <wait_deadline> <deps>
# Grava credencial, unidade de espera, unidade .mount e drop-ins, habilita e
# monta. Sobrescreve sem perguntar: quem chama já confirmou. Faz rollback se a
# montagem falhar. Devolve 0 em caso de sucesso.
# Writes the credential, wait unit, .mount unit and drop-ins, then enables and
# mounts. Overwrites without asking: the caller has already confirmed. Rolls
# back if mounting fails. Returns 0 on success.
provisionar_montagem() {
  local server="$1" share="$2" mountpoint="$3" username="$4" password="$5"
  local domain="$6" smbver="$7" boot_mode="$8" mount_timeout="$9"
  local wait_deadline="${10}" deps="${11}"

  local unit_name unit_file cred_file safe_server safe_share wait_unit=""
  unit_name="$(systemd-escape --path "$mountpoint")"
  unit_file="$UNIT_DIR/${unit_name}.mount"
  safe_server="$(echo "$server" | tr '.: ' '---')"
  safe_share="$(echo "$share" | tr '/ ' '--')"
  cred_file="/etc/samba-cred-${safe_server}-${safe_share}--${unit_name}.cred"

  # Pasta com conteúdo: o conteúdo some de vista enquanto estiver montado.
  # A non-empty directory: its contents vanish from view while mounted.
  if [[ -d "$mountpoint" ]] && [[ -n "$(ls -A "$mountpoint" 2>/dev/null)" ]]; then
    echo
    msg warn_nonempty; echo
    ls -la "$mountpoint"
    echo
    msg warn_hidden; echo
    echo
    msg dir_choice; echo
    menu_select \
      "$(msg dir_move_short)" \
      "$(msg dir_proceed_short)" \
      "$(msg dir_abort_short)"

    local local_backup
    case "$SELECTED_INDEX" in
      1)
        local_backup="${mountpoint}-local"
        msg moving; echo
        sudo mkdir -p "$local_backup"
        sudo mv "$mountpoint"/. "$local_backup"/ 2>/dev/null || true
        echo "$(msg moved_to) $local_backup"
        ;;
      2) msg warn_proceed; echo ;;
      *) msg aborted; echo; return 1 ;;
    esac
  fi

  echo "$(msg creating_mp) $mountpoint"
  sudo mkdir -p "$mountpoint"

  echo "$(msg creating_cred) $cred_file"
  sudo touch "$cred_file"
  sudo chown root:root "$cred_file"
  sudo chmod 600 "$cred_file"
  msg writing_cred; echo
  printf 'username=%s\npassword=%s\n' "$username" "$password" \
    | sudo tee "$cred_file" > /dev/null
  [[ -n "$domain" ]] && printf 'domain=%s\n' "$domain" | sudo tee -a "$cred_file" > /dev/null

  if (( wait_deadline > 0 )); then
    wait_unit="$(wait_unit_name "$unit_name")"
    echo "$(msg generating_wait) $UNIT_DIR/$wait_unit"
    gerar_unidade_espera "$unit_name" "$server" "$mountpoint" "$wait_deadline" > /dev/null
  fi

  echo "$(msg generating) $unit_file"
  gerar_unidade \
    "$unit_file" \
    "SMB Mount $mountpoint ($share)" \
    "//$server/$share" \
    "$mountpoint" \
    "credentials=$cred_file,vers=$smbver,iocharset=utf8,file_mode=0666,dir_mode=0777,noperm,_netdev" \
    "$boot_mode" \
    "$mount_timeout" \
    "$wait_unit"

  msg validating; echo
  validar_unidade "$unit_file" || {
    msg unit_error; echo
    sudo rm -f "$unit_file"
    [[ -n "$wait_unit" ]] && remover_unidade_espera "$unit_name" > /dev/null
    return 1
  }

  msg reloading_sd; echo
  sudo systemctl daemon-reload

  echo "$(msg enabling) ${unit_name}.mount"
  if ! sudo systemctl enable --now "${unit_name}.mount"; then
    echo
    msg enable_failed; echo
    sudo systemctl status "${unit_name}.mount" --no-pager || true
    echo
    local rollback=""
    read -rp "$(msg rollback_q)" rollback
    rollback="${rollback:-y}"
    if [[ "$rollback" == "y" || "$rollback" == "Y" ]]; then
      msg rollback_doing; echo
      sudo systemctl disable "${unit_name}.mount" 2>/dev/null || true
      sudo rm -f "$unit_file" "$cred_file"
      [[ -n "$wait_unit" ]] && remover_unidade_espera "$unit_name" > /dev/null
      sudo systemctl daemon-reload
      sudo systemctl reset-failed "${unit_name}.mount" 2>/dev/null || true
      sudo rmdir "$mountpoint" 2>/dev/null || true
      msg rollback_done; echo
    else
      msg rollback_kept; echo
    fi
    return 1
  fi

  if (( boot_mode > 1 )) && [[ -n "$deps" ]]; then
    echo
    # Divisão intencional em palavras: lista de serviços separada por espaços.
    # Intentional word splitting: whitespace-separated service list.
    # shellcheck disable=SC2086
    aplicar_dependencias "$unit_name" "$mountpoint" $deps
    sudo systemctl daemon-reload
  fi

  echo
  msg unit_status; echo
  sudo systemctl status "${unit_name}.mount" --no-pager || true

  msg mp_contents; echo
  ls -la "$mountpoint" || true
  return 0
}

# ╔══════════════════════════════════════════════════════════════╗
# ║  2. CRIAR MONTAGEM                                           ║
# ╚══════════════════════════════════════════════════════════════╝

criar_montagem() {
  if ! command -v mount.cifs &>/dev/null; then
    msg no_cifs; echo
    return
  fi

  echo
  # Um share vazio gera What=//servidor/ , que o mount.cifs rejeita com
  # "Invalid argument" só na hora de montar. Exigir aqui.
  # An empty share produces What=//server/ , which mount.cifs only rejects with
  # "Invalid argument" at mount time. Require it up front.
  local pasted_share=""
  while true; do
    read -rp "$(msg ask_server)" SERVER
    # Aceita colagem no estilo Windows (\\servidor\share) ou UNC (//servidor/share).
    # Accepts a Windows-style (\\server\share) or UNC (//server/share) paste.
    SERVER="${SERVER//\\//}"
    SERVER="${SERVER#//}"; SERVER="${SERVER#/}"
    if [[ "$SERVER" == */* ]]; then
      pasted_share="${SERVER#*/}"
      SERVER="${SERVER%%/*}"
    fi
    [[ -n "$SERVER" ]] && break
    echo "$(msg server_required)"
  done

  dica_endereco "$SERVER"

  [[ -n "$pasted_share" ]] && echo "$(msg share_detected) $pasted_share"

  while true; do
    read -rp "$(msg ask_share)" SHARE
    SHARE="${SHARE:-$pasted_share}"
    SHARE="${SHARE//\\//}"
    SHARE="${SHARE#/}"; SHARE="${SHARE%/}"
    [[ -n "$SHARE" ]] && break
    echo "$(msg share_required)"
  done
  local share_root="${SHARE%%/*}"

  while true; do
    read -rp "$(msg ask_mount)" MOUNTPOINT
    [[ -n "$MOUNTPOINT" ]] && break
    echo "$(msg mount_required)"
  done
  MOUNTPOINT="$(realpath -m "$MOUNTPOINT")"

  read -rp "$(msg ask_user)" USERNAME
  read -rsp "$(msg ask_pass)" PASSWORD
  echo
  read -rp "$(msg ask_domain)" DOMAIN
  read -rp "$(msg ask_smbver)" SMB_VERSION
  SMB_VERSION="${SMB_VERSION:-3.0}"

  perguntar_opcoes_boot

  local unit_file cred_file safe_server safe_share unit_name
  unit_name="$(systemd-escape --path "$MOUNTPOINT")"
  unit_file="$UNIT_DIR/${unit_name}.mount"
  safe_server="$(echo "$SERVER" | tr '.: ' '---')"
  safe_share="$(echo "$SHARE" | tr '/ ' '--')"
  cred_file="/etc/samba-cred-${safe_server}-${safe_share}--${unit_name}.cred"

  if [[ -f "$unit_file" ]]; then
    echo
    echo "$(msg unit_exists) $unit_file"
    local overwrite=""
    read -rp "$(msg overwrite_q)" overwrite
    overwrite="${overwrite:-n}"
    [[ "$overwrite" == "y" || "$overwrite" == "Y" ]] || { msg aborted; echo; return; }
  fi

  echo
  msg summary; echo
  echo "$(msg sum_server)//$SERVER/$SHARE"
  echo "$(msg sum_mount)$MOUNTPOINT"
  echo "$(msg sum_unit)$unit_file"
  echo "$(msg sum_cred)$cred_file"
  echo "$(msg sum_smbver)$SMB_VERSION"
  echo "$(msg sum_domain)${DOMAIN:-$(msg sum_nodomain)}"
  echo "$(msg sum_boot)$(resumo_boot)"
  echo
  local confirm=""
  read -rp "$(msg proceed)" confirm
  confirm="${confirm:-n}"
  [[ "$confirm" == "y" || "$confirm" == "Y" ]] || { msg aborted; echo; return; }

  if command -v smbclient &>/dev/null; then
    local MAX_AUTH_RETRIES=3
    local attempt=1
    while true; do
      echo
      echo "$(msg preflight_check) //$SERVER/$share_root"
      local PREFLIGHT_OUTPUT="" PREFLIGHT_FAILED=0
      if [[ -n "$DOMAIN" ]]; then
        PREFLIGHT_OUTPUT="$(PASSWD="$PASSWORD" timeout 15 smbclient "//$SERVER/$share_root" -U "$USERNAME" -W "$DOMAIN" -c "quit" 2>&1)" || PREFLIGHT_FAILED=1
      else
        PREFLIGHT_OUTPUT="$(PASSWD="$PASSWORD" timeout 15 smbclient "//$SERVER/$share_root" -U "$USERNAME" -c "quit" 2>&1)" || PREFLIGHT_FAILED=1
      fi
      if (( PREFLIGHT_FAILED == 0 )); then
        msg preflight_ok; echo
        break
      fi

      echo
      msg preflight_failed; echo
      echo "$PREFLIGHT_OUTPUT" | sed 's/^/    /' | head -n 5
      echo

      if echo "$PREFLIGHT_OUTPUT" | grep -q 'NT_STATUS_LOGON_FAILURE'; then
        msg auth_failed_hint; echo
        if (( attempt >= MAX_AUTH_RETRIES )); then
          msg auth_max_reached; echo
          return
        fi
        local remaining=$((MAX_AUTH_RETRIES - attempt))
        echo "$(msg auth_attempts_left) $remaining"
        local retry=""
        read -rp "$(msg auth_retry_q)" retry
        retry="${retry:-y}"
        if [[ "$retry" == "y" || "$retry" == "Y" ]]; then
          echo
          read -rp "$(msg ask_user)" USERNAME
          read -rsp "$(msg ask_pass)" PASSWORD
          echo
          read -rp "$(msg ask_domain)" DOMAIN
          attempt=$((attempt + 1))
          continue
        fi
      fi

      msg preflight_aborted; echo
      return
    done
  else
    echo
    msg preflight_skipped; echo
  fi

  if (( BOOT_MODE > 1 )); then
    echo
    verificar_wait_online
  fi

  provisionar_montagem \
    "$SERVER" "$SHARE" "$MOUNTPOINT" "$USERNAME" "$PASSWORD" "$DOMAIN" \
    "$SMB_VERSION" "$BOOT_MODE" "$MOUNT_TIMEOUT" "$WAIT_DEADLINE" "$DEP_SERVICES" \
    || return

  echo
  msg success; echo
}

# ╔══════════════════════════════════════════════════════════════╗
# ║  3. DESCOBRIR E ADICIONAR / DISCOVER AND ADD                 ║
# ╚══════════════════════════════════════════════════════════════╝

SCAN_PORT=445
SCAN_TIMEOUT=1
SCAN_BATCH=48
SCAN_PREFIX=""
SCAN_SELF_IP=""
SCAN_PLEN=""
SCAN_HOSTS=()

# detectar_prefixo_rede -> define SCAN_PREFIX ("192.168.68"), SCAN_SELF_IP, SCAN_PLEN
# Define globais em vez de imprimir: chamada por substituição de comando, as
# atribuições ficariam presas no subshell.
# Sets globals instead of printing: called through command substitution, the
# assignments would be trapped in the subshell.
detectar_prefixo_rede() {
  local iface cidr
  SCAN_PREFIX=""; SCAN_SELF_IP=""; SCAN_PLEN=""
  iface="$(ip -o -4 route show to default 2>/dev/null | awk '{print $5; exit}')"
  [[ -n "$iface" ]] || return 1
  cidr="$(ip -o -4 addr show dev "$iface" scope global 2>/dev/null | awk '{print $4; exit}')"
  [[ "$cidr" == */* ]] || return 1
  SCAN_SELF_IP="${cidr%%/*}"
  SCAN_PLEN="${cidr##*/}"
  SCAN_PREFIX="${SCAN_SELF_IP%.*}"
}

# escanear_rede <prefixo> -> SCAN_HOSTS
# Sondagem TCP paralela com o /dev/tcp do bash: sem nmap, sem dependência nova.
# Parallel TCP probe using bash's /dev/tcp: no nmap, no new dependency.
escanear_rede() {
  local base="$1" i tmp f
  SCAN_HOSTS=()
  tmp="$(mktemp -d)" || return 1
  for i in $(seq 1 254); do
    (
      timeout "$SCAN_TIMEOUT" bash -c "exec 3<>/dev/tcp/${base}.${i}/${SCAN_PORT}" 2>/dev/null \
        && : > "$tmp/$(printf '%03d' "$i")"
    ) &
    (( i % SCAN_BATCH == 0 )) && wait
  done
  wait
  for f in "$tmp"/*; do
    [[ -e "$f" ]] || continue
    SCAN_HOSTS+=("${base}.$((10#$(basename "$f")))")
  done
  rm -rf "$tmp"
}

# nome_do_host <ip> -> nome amigável, ou vazio; define HOST_NAME_SRC
# "dns" significa que o nome passou pelo nsswitch, o mesmo resolvedor que o
# /dev/tcp usa — então o serviço de espera também vai resolvê-lo. "netbios" vem
# do nmblookup: serve de rótulo, mas o systemd não resolve, então não dá para
# usá-lo como endereço de montagem.
# "dns" means the name went through nsswitch, the very resolver /dev/tcp uses —
# so the wait service will resolve it too. "netbios" comes from nmblookup: fine
# as a label, but systemd cannot resolve it, so it cannot be the mount address.
# Define globais em vez de imprimir: por substituição de comando as atribuições
# ficariam presas no subshell.
# Sets globals instead of printing: through command substitution the assignments
# would be trapped in the subshell.
HOST_NAME=""
HOST_NAME_SRC=""
nome_do_host() {
  local ip="$1" n=""
  HOST_NAME=""; HOST_NAME_SRC=""
  n="$(timeout 2 getent hosts "$ip" 2>/dev/null | awk '{print $2; exit}')" || true
  if [[ -n "$n" ]]; then
    HOST_NAME_SRC="dns"
  elif command -v nmblookup &>/dev/null; then
    n="$(timeout 3 nmblookup -A "$ip" 2>/dev/null \
         | awk '$2 == "<00>" && $0 !~ /GROUP/ {print $1; exit}')" || true
    [[ -n "$n" ]] && HOST_NAME_SRC="netbios"
  fi
  HOST_NAME="${n%%.*}"
}

# listar_shares <server> <user> <pass> <domain>
# -> SHARE_LIST, SHARE_COMMENTS, LIST_OUTPUT
# 0 ok | 1 falha do smbclient | 2 conectou mas nenhum share de disco visível
listar_shares() {
  local server="$1" user="$2" pass="$3" domain="$4"
  local out="" rc=0 kind name comment
  local args=(-L "//$server" -g)
  if [[ -n "$user" ]]; then args+=(-U "$user"); else args+=(-N); fi
  [[ -n "$domain" ]] && args+=(-W "$domain")

  SHARE_LIST=(); SHARE_COMMENTS=(); LIST_OUTPUT=""
  out="$(PASSWD="$pass" timeout 20 smbclient "${args[@]}" 2>&1)" || rc=$?
  LIST_OUTPUT="$out"
  (( rc != 0 )) && return 1

  # Saída -g: "Disk|nome|comentário". Shares administrativos (terminados em $)
  # e impressoras ficam de fora.
  # -g output: "Disk|name|comment". Administrative shares (ending in $) and
  # printers are left out.
  while IFS='|' read -r kind name comment; do
    [[ "$kind" == "Disk" ]] || continue
    [[ -n "$name" ]] || continue
    [[ "$name" == *'$' ]] && continue
    SHARE_LIST+=("$name")
    SHARE_COMMENTS+=("$comment")
  done <<< "$out"

  (( ${#SHARE_LIST[@]} > 0 )) || return 2
  return 0
}

# nome_pasta <share> -> nome de diretório seguro em minúsculas
# Usa casamento de padrão do bash, não tr: o tr é orientado a bytes e picaria
# caracteres UTF-8 (MÍDIA viraria m-dia).
# Uses bash pattern matching rather than tr: tr is byte-oriented and would
# mangle UTF-8 characters (MÍDIA would become m-dia).
nome_pasta() {
  local s="${1,,}"
  s="${s//[^[:alnum:]._-]/-}"
  while [[ "$s" == *--* ]]; do s="${s//--/-}"; done
  s="${s#-}"; s="${s%-}"
  s="${s#.}"
  echo "${s:-share}"
}

criar_montagem_auto() {
  if ! command -v mount.cifs &>/dev/null; then
    msg no_cifs; echo
    return
  fi
  # A listagem de shares é toda feita pelo smbclient; sem ele não há modo automático.
  # Share enumeration is entirely smbclient's job; without it there is no auto mode.
  if ! command -v smbclient &>/dev/null; then
    echo
    msg auto_need_smbclient; echo
    return
  fi

  SCAN_HOSTS=()
  detectar_prefixo_rede || true
  local prefix="$SCAN_PREFIX"

  echo
  if [[ -z "$prefix" ]]; then
    msg auto_no_net; echo
  else
    echo "$(msg auto_scanning) ${prefix}.0/24"
    msg auto_scan_wait; echo
    [[ -n "$SCAN_PLEN" ]] && (( SCAN_PLEN < 24 )) && { msg auto_wide_net; echo; }
    escanear_rede "$prefix"
    echo "$(msg auto_found) ${#SCAN_HOSTS[@]}"
  fi

  local labels=() h
  local host_names=() host_srcs=()
  for h in ${SCAN_HOSTS[@]+"${SCAN_HOSTS[@]}"}; do
    nome_do_host "$h"
    host_names+=("$HOST_NAME")
    host_srcs+=("$HOST_NAME_SRC")
    if [[ -n "$HOST_NAME" ]]; then
      labels+=("$h  ($HOST_NAME)")
    else
      labels+=("$h")
    fi
  done
  local n_hosts=${#labels[@]}
  labels+=("$(msg auto_manual_host)")
  labels+=("$(msg cancel)")

  echo
  msg auto_pick_host; echo
  menu_select "${labels[@]}"
  local pick="$SELECTED_INDEX"
  local SERVER=""

  if (( pick == 0 || pick == n_hosts + 2 )); then
    msg cancelled; echo
    return
  elif (( pick == n_hosts + 1 )); then
    echo
    while true; do
      read -rp "$(msg ask_server)" SERVER
      SERVER="${SERVER//\\//}"
      SERVER="${SERVER#//}"; SERVER="${SERVER#/}"; SERVER="${SERVER%%/*}"
      [[ -n "$SERVER" ]] && break
      echo "$(msg server_required)"
    done
  else
    SERVER="${SCAN_HOSTS[$((pick - 1))]}"
    local nome="${host_names[$((pick - 1))]}" fonte="${host_srcs[$((pick - 1))]}"
    if [[ -n "$nome" && "$fonte" == "dns" ]]; then
      echo
      local usar=""
      read -rp "$(msg hint_name_q)" usar
      usar="${usar:-y}"
      if [[ "$usar" == "y" || "$usar" == "Y" ]]; then
        SERVER="$nome"
        echo "$(msg hint_name_using) $SERVER"
      fi
    elif [[ -n "$nome" && "$fonte" == "netbios" ]]; then
      echo
      msg hint_netbios1
      msg hint_netbios2
    fi
  fi

  dica_endereco "$SERVER"

  # Credenciais, com retentativa: a própria listagem valida o login.
  # Credentials, with retries: the listing itself validates the login.
  local USERNAME PASSWORD DOMAIN
  local MAX_AUTH_RETRIES=3 attempt=1 rc=0
  while true; do
    echo
    read -rp "$(msg ask_user)" USERNAME
    read -rsp "$(msg ask_pass)" PASSWORD
    echo
    read -rp "$(msg ask_domain)" DOMAIN

    echo
    echo "$(msg auto_listing) //$SERVER"
    rc=0
    listar_shares "$SERVER" "$USERNAME" "$PASSWORD" "$DOMAIN" || rc=$?
    if (( rc == 0 )); then
      echo "$(msg auto_shares_found) ${#SHARE_LIST[@]}"
      break
    fi

    echo
    if (( rc == 2 )); then
      msg auto_no_shares; echo
    else
      msg auto_list_failed; echo
      echo "$LIST_OUTPUT" | sed 's/^/    /' | head -n 5
    fi
    echo
    if (( attempt >= MAX_AUTH_RETRIES )); then
      msg auth_max_reached; echo
      return
    fi
    echo "$(msg auth_attempts_left) $((MAX_AUTH_RETRIES - attempt))"
    local retry=""
    read -rp "$(msg auth_retry_q)" retry
    retry="${retry:-y}"
    [[ "$retry" == "y" || "$retry" == "Y" ]] || { msg aborted; echo; return; }
    attempt=$((attempt + 1))
  done

  echo
  msg auto_pick_shares; echo
  msg deps_hint; echo
  echo
  local slabels=() i
  for i in "${!SHARE_LIST[@]}"; do
    if [[ -n "${SHARE_COMMENTS[$i]}" ]]; then
      slabels+=("${SHARE_LIST[$i]}  —  ${SHARE_COMMENTS[$i]}")
    else
      slabels+=("${SHARE_LIST[$i]}")
    fi
  done
  menu_multiselect "${slabels[@]}"

  local chosen=()
  for i in ${SELECTED_INDEXES[@]+"${SELECTED_INDEXES[@]}"}; do
    chosen+=("${SHARE_LIST[$((i - 1))]}")
  done
  if (( ${#chosen[@]} == 0 )); then
    echo
    msg auto_none_chosen; echo
    return
  fi

  echo
  local base=""
  read -rp "$(msg auto_ask_base)" base
  base="$(realpath -m "${base:-$MOUNT_BASE}")"

  read -rp "$(msg ask_smbver)" SMB_VERSION
  SMB_VERSION="${SMB_VERSION:-3.0}"

  perguntar_opcoes_boot auto

  echo
  echo "$(msg auto_summary) ${#chosen[@]}"
  local mps=() sh mp exists=0
  for sh in "${chosen[@]}"; do
    mp="$base/$(nome_pasta "$sh")"
    mps+=("$mp")
    if [[ -f "$(unidade_de "$mp")" ]]; then
      printf '    //%s/%s -> %s   [%s]\n' "$SERVER" "$sh" "$mp" "$(msg auto_exists_mark)"
      exists=1
    else
      printf '    //%s/%s -> %s\n' "$SERVER" "$sh" "$mp"
    fi
  done
  echo "$(msg sum_smbver)$SMB_VERSION"
  echo "$(msg sum_domain)${DOMAIN:-$(msg sum_nodomain)}"
  echo "$(msg sum_boot)$(resumo_boot)"

  local overwrite_all=0 ans=""
  if (( exists == 1 )); then
    echo
    read -rp "$(msg auto_overwrite_q)" ans
    ans="${ans:-n}"
    [[ "$ans" == "y" || "$ans" == "Y" ]] && overwrite_all=1
  fi

  echo
  local confirm=""
  read -rp "$(msg proceed)" confirm
  confirm="${confirm:-n}"
  [[ "$confirm" == "y" || "$confirm" == "Y" ]] || { msg aborted; echo; return; }

  if (( BOOT_MODE > 1 )); then
    echo
    verificar_wait_online
  fi

  local ok=0 total=${#chosen[@]}
  for i in "${!chosen[@]}"; do
    sh="${chosen[$i]}"
    mp="${mps[$i]}"
    if (( overwrite_all == 0 )) && [[ -f "$(unidade_de "$mp")" ]]; then
      echo
      echo "$(msg auto_skipping) //$SERVER/$sh"
      continue
    fi
    echo
    echo "─── [$((i + 1))/$total] //$SERVER/$sh -> $mp"
    if provisionar_montagem \
         "$SERVER" "$sh" "$mp" "$USERNAME" "$PASSWORD" "$DOMAIN" \
         "$SMB_VERSION" "$BOOT_MODE" "$MOUNT_TIMEOUT" "$WAIT_DEADLINE" "$DEP_SERVICES"; then
      ok=$((ok + 1))
    fi
  done

  echo
  echo "$(msg auto_done) $ok/$total"
}

# ╔══════════════════════════════════════════════════════════════╗
# ║  4. EXCLUIR MONTAGEM                                         ║
# ╚══════════════════════════════════════════════════════════════╝

excluir_montagem() {
  coletar_montagens

  if [[ ${#UNIT_FILES[@]} -eq 0 ]]; then
    echo
    msg no_mounts; echo
    return
  fi

  echo
  msg mounts_avail; echo
  echo
  for i in "${!UNIT_FILES[@]}"; do
    UNIT_NAME="$(basename "${UNIT_FILES[$i]}")"
    echo "  $((i+1))) $UNIT_NAME"
    echo "       $(msg server_lbl):    ${WHATS[$i]}"
    echo "       $(msg mount_lbl):     ${WHERES[$i]}"
    echo "       $(msg status_lbl):    $(status_unidade "$UNIT_NAME")"
    echo "       $(msg boot_lbl):      $(boot_mode_label "${BOOTS[$i]}" "${WAITS[$i]}")"
    echo "       $(msg cred_lbl): ${CREDS[$i]:-$(msg cred_undef)}"
    echo
  done

  local n=${#UNIT_FILES[@]}
  local labels=()
  for i in "${!UNIT_FILES[@]}"; do
    labels+=("$(basename "${UNIT_FILES[$i]}")")
  done
  labels+=("$(msg remove_all)")
  labels+=("$(msg cancel)")

  menu_select "${labels[@]}"

  SELECTED_UNITS=()
  SELECTED_WHERES=()
  SELECTED_CREDS=()

  local all_idx=$((n + 1))
  local cancel_idx=$((n + 2))

  if (( SELECTED_INDEX == 0 || SELECTED_INDEX == cancel_idx )); then
    msg cancelled; echo
    return
  elif (( SELECTED_INDEX == all_idx )); then
    SELECTED_UNITS=("${UNIT_FILES[@]}")
    SELECTED_WHERES=("${WHERES[@]}")
    SELECTED_CREDS=("${CREDS[@]}")
    for cred_file in /etc/samba-cred*.cred; do
      [[ -f "$cred_file" ]] || continue
      already=0
      for c in ${SELECTED_CREDS[@]+"${SELECTED_CREDS[@]}"}; do
        [[ "$c" == "$cred_file" ]] && already=1 && break
      done
      [[ $already -eq 0 ]] && SELECTED_CREDS+=("$cred_file") || true
    done
  elif (( SELECTED_INDEX >= 1 && SELECTED_INDEX <= n )); then
    IDX=$((SELECTED_INDEX - 1))
    SELECTED_UNITS=("${UNIT_FILES[$IDX]}")
    SELECTED_WHERES=("${WHERES[$IDX]}")
    SELECTED_CREDS=("${CREDS[$IDX]}")
  else
    msg invalid_opt; echo
    return
  fi

  echo
  msg will_remove; echo
  echo
  for u in "${SELECTED_UNITS[@]}";  do echo "  $(msg unit_lbl):   $(basename "$u")"; done
  for w in "${SELECTED_WHERES[@]}"; do echo "  $(msg mount_lbl):  $w"; done
  for c in ${SELECTED_CREDS[@]+"${SELECTED_CREDS[@]}"}; do [[ -n "$c" ]] && echo "  $(msg cred_lbl): $c"; done
  echo

  read -rp "$(msg confirm_remove)" CONFIRM
  CONFIRM="${CONFIRM:-n}"
  [[ "$CONFIRM" == "y" || "$CONFIRM" == "Y" ]] || { msg aborted; echo; return; }

  echo
  msg unmounting; echo
  for mountpoint in "${SELECTED_WHERES[@]}"; do
    if mountpoint -q "$mountpoint" 2>/dev/null; then
      sudo umount -l "$mountpoint" 2>/dev/null \
        && echo "$(msg unmounted) $mountpoint" \
        || echo "$(msg unmount_fail) $mountpoint"
    else
      echo "$(msg already_unmnt) $mountpoint"
    fi
  done

  msg disabling; echo
  for unit_file in "${SELECTED_UNITS[@]}"; do
    UNIT_NAME="$(basename "$unit_file")"
    sudo systemctl disable --now "$UNIT_NAME" 2>/dev/null || true
    echo "$(msg disabled) $UNIT_NAME"
  done

  msg deps_removing; echo
  for unit_file in "${SELECTED_UNITS[@]}"; do
    UNIT_NAME="$(basename "$unit_file")"
    remover_dependencias "${UNIT_NAME%.mount}"
  done

  msg removing_wait; echo
  for unit_file in "${SELECTED_UNITS[@]}"; do
    UNIT_NAME="$(basename "$unit_file")"
    remover_unidade_espera "${UNIT_NAME%.mount}"
  done

  msg removing_units; echo
  for unit_file in "${SELECTED_UNITS[@]}"; do
    sudo rm -f "$unit_file"
    echo "$(msg removed) $unit_file"
  done

  msg removing_creds; echo
  for cred_file in ${SELECTED_CREDS[@]+"${SELECTED_CREDS[@]}"}; do
    [[ -n "$cred_file" && -f "$cred_file" ]] || continue
    sudo rm -f "$cred_file"
    echo "$(msg removed) $cred_file"
  done

  msg removing_dirs; echo
  for mountpoint in "${SELECTED_WHERES[@]}"; do
    sudo rmdir "$mountpoint" 2>/dev/null \
      && echo "$(msg removed) $mountpoint" \
      || echo "$(msg ignored_dir) $mountpoint"
  done

  msg reloading; echo
  sudo systemctl daemon-reload
  sudo systemctl reset-failed

  echo
  msg remove_done; echo
}

# ╔══════════════════════════════════════════════════════════════╗
# ║  5. EDITAR MONTAGEM                                          ║
# ╚══════════════════════════════════════════════════════════════╝

editar_montagem() {
  coletar_montagens

  if [[ ${#UNIT_FILES[@]} -eq 0 ]]; then
    echo
    msg no_mounts; echo
    return
  fi

  echo
  msg mounts_avail; echo
  echo
  for i in "${!UNIT_FILES[@]}"; do
    UNIT_NAME="$(basename "${UNIT_FILES[$i]}")"
    echo "  $((i+1))) $UNIT_NAME"
    echo "       $(msg server_lbl):    ${WHATS[$i]}"
    echo "       $(msg mount_lbl):     ${WHERES[$i]}"
    echo "       $(msg status_lbl):    $(status_unidade "$UNIT_NAME")"
    echo "       $(msg boot_lbl):      $(boot_mode_label "${BOOTS[$i]}" "${WAITS[$i]}")"
    echo "       $(msg cred_lbl): ${CREDS[$i]:-$(msg cred_undef)}"
    echo
  done

  local n=${#UNIT_FILES[@]}
  local labels=()
  for i in "${!UNIT_FILES[@]}"; do
    labels+=("$(basename "${UNIT_FILES[$i]}")")
  done
  labels+=("$(msg cancel)")

  menu_select "${labels[@]}"

  local cancel_idx=$((n + 1))
  if (( SELECTED_INDEX == 0 || SELECTED_INDEX == cancel_idx )); then
    msg cancelled; echo
    return
  fi

  if (( SELECTED_INDEX < 1 || SELECTED_INDEX > n )); then
    msg invalid_opt; echo
    return
  fi

  IDX=$((SELECTED_INDEX - 1))
  TARGET_UNIT="${UNIT_FILES[$IDX]}"
  TARGET_WHERE="${WHERES[$IDX]}"
  TARGET_CRED="${CREDS[$IDX]}"
  UNIT_NAME="$(basename "$TARGET_UNIT")"

  echo
  msg edit_what; echo
  menu_select \
    "$(msg edit_opt_creds)" \
    "$(msg edit_opt_smbver)" \
    "$(msg edit_opt_boot)" \
    "$(msg edit_opt_deps)" \
    "$(msg cancel)"

  local FIELD="$SELECTED_INDEX"
  if (( FIELD == 0 || FIELD == 5 )); then
    msg cancelled; echo
    return
  fi

  local REENABLE=0
  # Alterar só os drop-ins de outros serviços não justifica remontar.
  # Changing only other services' drop-ins is no reason to remount.
  local REMOUNT=1

  case "$FIELD" in
    1)
      if [[ -z "$TARGET_CRED" || ! -f "$TARGET_CRED" ]]; then
        echo "$(msg cred_not_found) ${TARGET_CRED:-?}"; echo
        return
      fi
      echo
      read -rp "$(msg ask_user)" USERNAME
      read -rsp "$(msg ask_pass)" PASSWORD
      echo
      read -rp "$(msg ask_domain)" DOMAIN

      msg writing_cred; echo
      printf 'username=%s\npassword=%s\n' "$USERNAME" "$PASSWORD" \
        | sudo tee "$TARGET_CRED" > /dev/null
      [[ -n "$DOMAIN" ]] && printf 'domain=%s\n' "$DOMAIN" | sudo tee -a "$TARGET_CRED" > /dev/null
      sudo chown root:root "$TARGET_CRED"
      sudo chmod 600 "$TARGET_CRED"
      ;;
    2)
      CURRENT_VER="$(grep -m1 -oE 'vers=[^,]+' "$TARGET_UNIT" | cut -d= -f2 || echo "?")"
      echo
      echo "$(msg current_smbver) $CURRENT_VER"
      read -rp "$(msg ask_smbver)" NEW_VER
      NEW_VER="${NEW_VER:-3.0}"

      echo "$(msg generating) $TARGET_UNIT"
      sudo sed -i -E "s/(vers=)[^,]+/\1${NEW_VER}/" "$TARGET_UNIT"
      ;;
    3)
      local CUR_MODE CUR_WAIT NEW_MODE NEW_TMO NEW_WAIT NEW_DEADLINE
      local DESC WHAT WHERE OPTS SRV
      CUR_MODE="$(unit_boot_mode "$TARGET_UNIT")"
      CUR_WAIT="$(unit_wait_unit "$TARGET_UNIT")"
      echo
      echo "$(msg current_boot) $(boot_mode_label "$CUR_MODE" "$CUR_WAIT")"
      echo
      msg boot_q; echo
      menu_select \
        "$(msg boot_opt_nowait)" \
        "$(msg boot_opt_wait)" \
        "$(msg boot_opt_require)" \
        "$(msg cancel)"
      NEW_MODE="$SELECTED_INDEX"
      if (( NEW_MODE == 0 || NEW_MODE == 4 )); then
        msg cancelled; echo
        return
      fi

      NEW_TMO=30
      NEW_DEADLINE=0
      if (( NEW_MODE > 1 )); then
        (( NEW_MODE == 3 )) && { echo; msg boot_warn_require; echo; }
        echo
        read -rp "$(msg ask_boot_timeout)" NEW_TMO
        NEW_TMO="${NEW_TMO:-90}"
        [[ "$NEW_TMO" =~ ^[0-9]+$ ]] || NEW_TMO=90

        echo
        msg wait_srv_hint1
        msg wait_srv_hint2
        msg wait_srv_hint3
        msg wait_srv_hint4
        echo
        local ANS=""
        read -rp "$(msg wait_srv_q)" ANS
        ANS="${ANS:-y}"
        if [[ "$ANS" == "y" || "$ANS" == "Y" ]]; then
          read -rp "$(msg ask_wait_timeout)" NEW_DEADLINE
          NEW_DEADLINE="${NEW_DEADLINE:-600}"
          [[ "$NEW_DEADLINE" =~ ^[0-9]+$ ]] && (( NEW_DEADLINE > 0 )) || NEW_DEADLINE=600
        fi
      fi

      DESC="$(grep -m1 '^Description=' "$TARGET_UNIT" | cut -d= -f2-)"
      WHAT="$(grep -m1 '^What=' "$TARGET_UNIT" | cut -d= -f2-)"
      WHERE="$(grep -m1 '^Where=' "$TARGET_UNIT" | cut -d= -f2-)"
      OPTS="$(grep -m1 '^Options=' "$TARGET_UNIT" | cut -d= -f2-)"
      # nofail é reaplicado por gerar_unidade conforme o modo escolhido.
      # nofail is re-applied by gerar_unidade according to the chosen mode.
      OPTS="$(sed -E 's/(^|,)nofail(,|$)/\1/; s/,$//; s/^,//' <<< "$OPTS")"

      if (( NEW_MODE > 1 )); then
        echo
        verificar_wait_online
      fi

      # //servidor/share -> servidor
      SRV="${WHAT#//}"
      SRV="${SRV%%/*}"

      NEW_WAIT=""
      if (( NEW_DEADLINE > 0 )); then
        NEW_WAIT="$(wait_unit_name "${UNIT_NAME%.mount}")"
        echo
        echo "$(msg generating_wait) $UNIT_DIR/$NEW_WAIT"
        gerar_unidade_espera "${UNIT_NAME%.mount}" "$SRV" "$WHERE" "$NEW_DEADLINE" > /dev/null
      elif [[ -n "$CUR_WAIT" ]]; then
        echo
        msg removing_wait; echo
        remover_unidade_espera "${UNIT_NAME%.mount}"
      fi

      echo
      echo "$(msg generating) $TARGET_UNIT"
      gerar_unidade "$TARGET_UNIT" "$DESC" "$WHAT" "$WHERE" "$OPTS" "$NEW_MODE" "$NEW_TMO" "$NEW_WAIT"
      REENABLE=1
      ;;
    4)
      local ESC CUR_DEPS
      ESC="${UNIT_NAME%.mount}"
      CUR_DEPS="$(listar_dependencias "$ESC")"
      echo
      echo "$(msg current_deps) ${CUR_DEPS:-$(msg deps_none_now)}"

      escolher_dependencias "$CUR_DEPS"

      echo
      msg deps_updating; echo
      remover_dependencias "$ESC"
      if [[ -n "$DEP_SERVICES" ]]; then
        # Divisão intencional em palavras: lista separada por espaços.
        # Intentional word splitting: whitespace-separated list.
        # shellcheck disable=SC2086
        aplicar_dependencias "$ESC" "$TARGET_WHERE" $DEP_SERVICES
      fi
      REMOUNT=0
      ;;
    *)
      msg invalid_opt; echo
      return
      ;;
  esac

  msg validating; echo
  validar_unidade "$TARGET_UNIT" || {
    msg unit_error; echo
    return
  }

  msg reloading_sd; echo
  sudo systemctl daemon-reload

  # A troca de modo muda a seção [Install]; refazer os symlinks.
  # Switching modes changes the [Install] section; redo the symlinks.
  if (( REENABLE == 1 )); then
    echo "$(msg enabling) $UNIT_NAME"
    sudo systemctl disable "$UNIT_NAME" &>/dev/null || true
    sudo systemctl enable "$UNIT_NAME" || true
  fi

  if (( REMOUNT == 1 )) && mountpoint -q "$TARGET_WHERE" 2>/dev/null; then
    echo "$(msg remounting) $UNIT_NAME"
    sudo systemctl restart "$UNIT_NAME" || true
  fi

  msg unit_status; echo
  sudo systemctl status "$UNIT_NAME" --no-pager || true

  echo
  msg edit_done; echo
}

# ╔══════════════════════════════════════════════════════════════╗
# ║  MENU PRINCIPAL                                              ║
# ╚══════════════════════════════════════════════════════════════╝

# A checagem roda uma vez só. Se algo faltava, pausa para a pessoa ler antes de
# o menu rolar a tela.
# The check runs once. If something was missing, pause so it can be read before
# the menu scrolls it away.
verificar_dependencias || { echo; read -rp "$(msg press_enter)" _; }
relatar_docker
mostrar_recomendacoes

while true; do
  echo
  echo "╔══════════════════════════════════════╗"
  printf "║  %-36s║\n" "$(msg title)"
  printf "║  %-36s║\n" "$(msg title_by)"
  echo "╚══════════════════════════════════════╝"
  echo

  menu_select \
    "$(msg menu_list)" \
    "$(msg menu_create)" \
    "$(msg menu_auto)" \
    "$(msg menu_delete)" \
    "$(msg menu_edit)" \
    "$(msg menu_exit)"

  case "$SELECTED_INDEX" in
    1) listar_montagens ;;
    2) criar_montagem ;;
    3) criar_montagem_auto ;;
    4) excluir_montagem ;;
    5) editar_montagem ;;
    6)
      echo
      msg thanks_line1; echo
      msg thanks_line2; echo
      echo "https://github.com/rogercrocha/smb-wizard-for-linux"
      echo
      exit 0
      ;;
    0) msg leaving; echo; exit 0 ;;
  esac

  echo
  read -rp "$(msg press_enter)" _
done
