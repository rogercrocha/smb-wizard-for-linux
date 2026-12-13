#!/usr/bin/env bash
# smb-wizard.sh
# Gerenciador interativo de montagens SMB via systemd.
# Interactive SMB mount manager via systemd.

set -euo pipefail

UNIT_DIR="/etc/systemd/system"

# ╔══════════════════════════════════════════════════════════════╗
# ║  APARÊNCIA / LOOK                                            ║
# ╚══════════════════════════════════════════════════════════════╝
#
# Só terminal, sem interface gráfica: roda igual em qualquer distribuição, por
# SSH e no modo console do Steam Deck. Cores só num terminal de verdade e sem
# NO_COLOR (https://no-color.org); símbolos Unicode só com locale UTF-8.
# Terminal only, no GUI: it runs the same on any distribution, over SSH and in
# the Steam Deck's console mode. Colours only on a real terminal without
# NO_COLOR; Unicode symbols only with a UTF-8 locale.

C_0="" C_B="" C_D="" C_CIANO="" C_VERDE="" C_AMAR="" C_VERM="" C_SEL=$'\e[7m'
if [[ -t 1 && -z "${NO_COLOR:-}" && "${TERM:-dumb}" != dumb ]]; then
  C_0=$'\e[0m'; C_B=$'\e[1m'; C_D=$'\e[2m'
  C_CIANO=$'\e[36m'; C_VERDE=$'\e[32m'; C_AMAR=$'\e[33m'; C_VERM=$'\e[31m'
  C_SEL=$'\e[1;30;46m'
fi
[[ -t 1 ]] || C_SEL=""
_loc="${LC_ALL:-${LC_CTYPE:-${LANG:-}}}"
if [[ "$(locale charmap 2>/dev/null)" == "UTF-8" || "${_loc,,}" == *utf-8* || "${_loc,,}" == *utf8* ]]; then
  S_OK="✔" S_ERRO="✘" S_AVISO="!" S_SETA="›" S_LINHA="─"
else
  S_OK="+" S_ERRO="x" S_AVISO="!" S_SETA=">" S_LINHA="-"
fi

# linha_ok | linha_erro | linha_aviso <texto>: uma linha com símbolo e cor
linha_ok()    { printf '  %s%s%s %s\n' "$C_VERDE$C_B" "$S_OK" "$C_0" "$*"; }
linha_erro()  { printf '  %s%s%s %s\n' "$C_VERM$C_B" "$S_ERRO" "$C_0" "$*"; }
linha_aviso() { printf '  %s%s%s %s\n' "$C_AMAR$C_B" "$S_AVISO" "$C_0" "$*"; }
# comando_txt <comando>: um comando para a pessoa copiar, destacado
comando_txt() { printf '      %s%s%s\n' "$C_CIANO" "$*" "$C_0"; }

# secao <título>: título de etapa com um traço até a largura da tela
secao() {
  if (( TELA_ALT == 1 )); then
    tela "${TRILHA:+$TRILHA $S_SETA }$1"
    return
  fi
  local larg traco="" i
  larg="$(tput cols 2>/dev/null || echo 60)"; (( larg > 70 )) && larg=70
  for (( i = ${#1} + 4; i < larg; i++ )); do traco+="$S_LINHA"; done
  echo
  printf '%s%s %s %s%s\n' "$C_CIANO$C_B" "$S_LINHA" "$1" "$traco" "$C_0"
}

# gravar_credencial <arquivo> <usuário> <senha> [domínio]
# O arquivo nasce vazio com 0600 e dono root, e só então recebe a senha: em
# nenhum instante ela fica legível por outro usuário, nem se o arquivo tiver
# sumido ou estiver com outra permissão. A senha vai pelo printf embutido do
# bash, que não aparece na lista de processos.
# The file is created empty, 0600 and owned by root, and only then gets the
# password: at no moment can another user read it, even if the file was gone or
# had other permissions. The password goes through bash's builtin printf, which
# does not show up in the process list.
gravar_credencial() {
  local f="$1" u="$2" p="$3" d="${4:-}"
  sudo install -m 600 -o root -g root /dev/null "$f"
  {
    printf 'username=%s\npassword=%s\n' "$u" "$p"
    if [[ -n "$d" ]]; then printf 'domain=%s\n' "$d"; fi
  } | sudo tee "$f" > /dev/null
}

# ╔══════════════════════════════════════════════════════════════╗
# ║  DETECÇÃO DE IDIOMA / LANGUAGE DETECTION                     ║
# ╚══════════════════════════════════════════════════════════════╝

detect_lang() {
  local lang="${LC_ALL:-${LANG:-${LANGUAGE:-}}}" pid linha
  # Com sudo, o LANG de quem chamou costuma ficar para trás (env_reset). Busca
  # o idioma nos processos acima (o shell de quem rodou o sudo) e, por fim, no
  # idioma do sistema.
  # Under sudo the caller's LANG is usually dropped (env_reset). Look for it in
  # the processes above (the shell of whoever ran sudo) and, last, in the
  # system language.
  if [[ -z "$lang" || "$lang" == C || "$lang" == C.* || "$lang" == POSIX ]] && [[ -n "${SUDO_USER:-}" ]]; then
    pid=$PPID
    while [[ -n "$pid" && "$pid" -gt 1 ]]; do
      linha="$(tr '\0' '\n' < "/proc/$pid/environ" 2>/dev/null | grep -m1 -E '^(LC_ALL|LANG)=.' || true)"
      if [[ -n "$linha" ]]; then lang="${linha#*=}"; break; fi
      pid="$(awk '/^PPid:/ {print $2}' "/proc/$pid/status" 2>/dev/null)"
    done
  fi
  if [[ -z "$lang" || "$lang" == C || "$lang" == C.* || "$lang" == POSIX ]]; then
    lang="$(grep -m1 -oP '^LANG=\K.*' /etc/default/locale /etc/locale.conf 2>/dev/null | head -n1 | cut -d: -f2- | tr -d '"')"
  fi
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
    rec_boot)        echo "    3. Se o servidor pode ligar depois desta máquina ou reiniciar sozinho, escolha" ;;
    rec_boot2)       echo "       o modo de boot \"guardião\": o boot não trava e a montagem volta sozinha." ;;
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
    boot_opt_guard)  echo "Guardião: não trava o boot e monta quando o servidor aparecer, inclusive depois de ele reiniciar (recomendado)" ;;
    boot_mode_guard) echo "guardião (monta quando o servidor aparecer)" ;;
    guard_hint1)     echo "O guardião é um timer que roda a cada 30 s: monta o que estiver desmontado assim que o" ;;
    guard_hint2)     echo "servidor responder, remonta o que travar depois de o servidor reiniciar e religa os" ;;
    guard_hint3)     echo "serviços que dependem da montagem (ex.: Docker). O boot nunca fica esperando." ;;
    guard_installing) echo "==> Instalando o guardião das montagens:" ;;
    guard_installed) echo "    Guardião ativo:" ;;
    guard_removing)  echo "==> Nenhuma montagem usa mais o guardião; removendo-o..." ;;
    migrate_title)   echo "==> Convertendo montagens SMB para o modo guardião" ;;
    migrate_unit)    echo "    Convertida:" ;;
    migrate_skip)    echo "    Já está no modo guardião:" ;;
    migrate_none)    echo "Nenhuma montagem SMB encontrada." ;;
    migrate_done)    echo "Pronto. As montagens ativas continuam montadas; o novo modo vale a partir de agora e no próximo boot." ;;
    need_root)       echo "ERRO: rode com sudo." ;;
    owner_q)         echo "Quem pode usar os arquivos desta montagem nesta máquina? (usuário deste computador, não o do NAS)" ;;
    owner_opt_me)    echo "Só o usuário" ;;
    owner_opt_me2)   echo "(e o root; recomendado)" ;;
    owner_opt_other) echo "Outro usuário" ;;
    owner_opt_all)   echo "Todos os usuários e serviços desta máquina (sem checagem de permissão)" ;;
    ask_owner_user)  echo "Nome do usuário: " ;;
    owner_unknown)   echo "Usuário não encontrado:" ;;
    sum_owner)       echo "    Acesso:      " ;;
    perm_all)        echo "todos os usuários (noperm)" ;;
    perm_user)       echo "só" ;;
    edit_opt_perm)   echo "Permissões (quem pode usar)" ;;
    current_perm)    echo "Acesso atual:" ;;
    owner_set)       echo "    Permissões:" ;;
    remount_title)   echo "==> Remontando:" ;;
    remount_stop)    echo "    Parando para remontar:" ;;
    remount_ok)      echo "    Montado:" ;;
    remount_fail)    echo "    ERRO ao montar (o guardião tentará de novo):" ;;
    remount_start)   echo "    Religando:" ;;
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
    rec_boot)        echo "    3. If the server may come up after this machine or reboot on its own, pick" ;;
    rec_boot2)       echo "       the \"guard\" boot mode: boot never blocks and the mount comes back by itself." ;;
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
    boot_opt_guard)  echo "Guard: never blocks boot and mounts as soon as the server shows up, also after it reboots (recommended)" ;;
    boot_mode_guard) echo "guard (mounts when the server shows up)" ;;
    guard_hint1)     echo "The guard is a timer that runs every 30 s: it mounts whatever is unmounted as soon as the" ;;
    guard_hint2)     echo "server answers, remounts what got stuck after the server rebooted and brings back the" ;;
    guard_hint3)     echo "services that depend on the mount (e.g. Docker). Boot never waits." ;;
    guard_installing) echo "==> Installing the mount guard:" ;;
    guard_installed) echo "    Guard active:" ;;
    guard_removing)  echo "==> No mount uses the guard anymore; removing it..." ;;
    migrate_title)   echo "==> Converting SMB mounts to guard mode" ;;
    migrate_unit)    echo "    Converted:" ;;
    migrate_skip)    echo "    Already in guard mode:" ;;
    migrate_none)    echo "No SMB mounts found." ;;
    migrate_done)    echo "Done. Active mounts stay mounted; the new mode applies from now on and at next boot." ;;
    need_root)       echo "ERROR: run with sudo." ;;
    owner_q)         echo "Who may use this mount's files on this machine? (a user of this computer, not the NAS's)" ;;
    owner_opt_me)    echo "Only user" ;;
    owner_opt_me2)   echo "(and root; recommended)" ;;
    owner_opt_other) echo "Another user" ;;
    owner_opt_all)   echo "Every user and service on this machine (no permission checks)" ;;
    ask_owner_user)  echo "User name: " ;;
    owner_unknown)   echo "User not found:" ;;
    sum_owner)       echo "    Access:      " ;;
    perm_all)        echo "every user (noperm)" ;;
    perm_user)       echo "only" ;;
    edit_opt_perm)   echo "Permissions (who may use it)" ;;
    current_perm)    echo "Current access:" ;;
    owner_set)       echo "    Permissions:" ;;
    remount_title)   echo "==> Remounting:" ;;
    remount_stop)    echo "    Stopping to remount:" ;;
    remount_ok)      echo "    Mounted:" ;;
    remount_fail)    echo "    ERROR mounting (the guard will retry):" ;;
    remount_start)   echo "    Starting again:" ;;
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
        printf "%s  %s %d) %s  \e[0m\n" "$C_SEL" "$S_SETA" "$((idx+1))" "${options[$idx]}"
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
  # MULTISELECT_PRESELECTED: labels that start out checked ("*" = all).
  local pre
  for ((i = 0; i < n; i++)); do
    marks[i]=0
    [[ "${MULTISELECT_PRESELECTED:-}" == "*" ]] && { marks[i]=1; continue; }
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
#
# Modo 4 - guardião: nofail + WantedBy=multi-user.target, sem ordem contra o
#          remote-fs.target, e o timer smb-wizard-guard tenta de novo a cada 30 s
#          enquanto o servidor não estiver pronto e remonta se a montagem travar.
#          Os modos 2 e 3 seguram o remote-fs.target, e com ele o
#          systemd-user-sessions: enquanto o servidor não responde, ninguém
#          consegue logar e os serviços de usuário (linger) não sobem.
# Mode 4 - guard: nofail + WantedBy=multi-user.target, not ordered against
#          remote-fs.target; the smb-wizard-guard timer retries every 30 s while
#          the server is not ready and remounts if the mount gets stuck.
#          Modes 2 and 3 hold remote-fs.target, and with it
#          systemd-user-sessions: while the server is silent nobody can log in
#          and user services (linger) do not start.

GUARD_MARK="# smb-wizard: guard"
# Modo 5 - sob demanda (automount): a unidade .automount fica de pé e a
#          montagem só acontece quando alguém abre a pasta; depois de 10 min sem
#          uso ela se desfaz sozinha. Para notebook e Steam Deck, que saem da
#          rede de casa: fora dela nada fica tentando nem travado.
# Mode 5 - on demand (automount): the .automount unit stays up and the share is
#          only mounted when someone opens the folder; after 10 idle minutes it
#          lets go by itself. For laptops and the Steam Deck, which leave the
#          home network: away from it nothing keeps retrying or hangs.
AUTO_MARK="# smb-wizard: automount"
# Toda unidade gerada leva a versão que a criou, para uma atualização futura
# saber de onde cada pasta veio sem adivinhar.
# Every generated unit carries the version that made it, so a future upgrade
# knows where each folder came from without guessing.
REPO_URL="https://github.com/rogercrocha/smb-wizard-for-linux"

# cabecalho_unidade: as duas linhas de comentário que abrem toda unidade gerada.
# A detecção olha o endereço e o "Ver.:", que não mudam com o idioma.
# cabecalho_unidade: the two comment lines at the top of every generated unit.
# Detection looks at the address and "Ver.:", which do not change with language.
cabecalho_unidade() {
  printf '# %s %s\n# Ver.: %s\n' "$(t 'Montagem feita pelo' 'Mount made by')" "$REPO_URL" "$VERSION"
}

# versao_unidade <unit_file> -> versão que escreveu a unidade, ou vazio
versao_unidade() {
  grep -qF "$REPO_URL" "$1" 2>/dev/null || return 0
  grep -m1 -oP '^# Ver\.: \K[0-9][0-9A-Za-z.+-]*' "$1" 2>/dev/null || true
}
AUTO_IDLE=600

# automount_de <unit_file .mount> -> caminho da unidade .automount irmã
automount_de() { echo "${1%.mount}.automount"; }

# unit_boot_mode <unit_file> -> 1 | 2 | 3 | 4 | 5
unit_boot_mode() {
  local f="$1"
  if grep -qxF "$AUTO_MARK" "$f" 2>/dev/null; then
    echo 5
  elif grep -qxF "$GUARD_MARK" "$f" 2>/dev/null; then
    echo 4
  elif grep -q '^RequiredBy=remote-fs.target' "$f" 2>/dev/null; then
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
    4) label="$(msg boot_mode_guard)" ;;
    5) label="$(t 'sob demanda (conecta quando a pasta é aberta)' 'on demand (connects when the folder is opened)')" ;;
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
    5)
      deps="$AUTO_MARK
Wants=network-online.target
After=network-online.target"
      opts="${opts},nofail"
      [[ "$opts" == *echo_interval=* ]] || opts="${opts},echo_interval=10"
      install_line=""
      ;;
    4)
      # Wants em vez de Requires: sem rede a tentativa falha e o guardião repete.
      # Wants instead of Requires: with no network the attempt fails and the guard retries.
      deps="$GUARD_MARK
Wants=network-online.target
After=network-online.target"
      opts="${opts},nofail"
      [[ "$opts" == *echo_interval=* ]] || opts="${opts},echo_interval=10"
      install_line="WantedBy=multi-user.target"
      ;;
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
$(cabecalho_unidade)
[Unit]
Description=$desc
${deps}

[Mount]
What=$what
Where=$where
Type=cifs
Options=$opts
TimeoutSec=$tmo
$( [[ -n "$install_line" ]] && printf '\n[Install]\n%s' "$install_line" )
EOF
  sudo chown root:root "$unit_file"
  sudo chmod 644 "$unit_file"

  # A .automount acompanha o modo 5 e sai nos outros.
  # The .automount goes with mode 5 and leaves with the others.
  local auto; auto="$(automount_de "$unit_file")"
  if (( mode == 5 )); then
    sudo tee "$auto" > /dev/null <<EOF
$(cabecalho_unidade)
[Unit]
Description=Automount $desc
$AUTO_MARK

[Automount]
Where=$where
TimeoutIdleSec=$AUTO_IDLE

[Install]
WantedBy=multi-user.target
EOF
    sudo chown root:root "$auto"
    sudo chmod 644 "$auto"
  elif [[ -f "$auto" ]]; then
    sudo systemctl disable --now "$(basename "$auto")" &>/dev/null || true
    sudo rm -f "$auto"
  fi
}

# ligar_unidade <unit_file .mount>
# Liga a montagem do jeito do modo dela. No modo 5, se a pasta já estiver
# montada, para a montagem antes de ligar a .automount (o systemd recusa
# automount sobre um ponto já montado), parando e religando os serviços que
# dependem dela; depois abre a pasta uma vez para conferir que monta.
# Enables the mount the way its mode wants. In mode 5, if the folder is already
# mounted, stops the mount before starting the .automount (systemd refuses an
# automount over a path that is already mounted), stopping and restarting the
# services that depend on it; then opens the folder once to check it mounts.
ligar_unidade() {
  local f="$1" unit auto where dep parados=()
  unit="$(basename "$f")"
  if (( $(unit_boot_mode "$f") != 5 )); then
    sudo systemctl enable --now "$unit"
    return
  fi
  auto="$(basename "$(automount_de "$f")")"
  where="$(grep -m1 '^Where=' "$f" | cut -d= -f2-)"
  sudo systemctl disable "$unit" &>/dev/null || true
  if findmnt -rn -t cifs --mountpoint "$where" &>/dev/null; then
    for dep in $(listar_dependencias "${unit%.mount}"); do
      systemctl is-active -q "$dep" || continue
      [[ "$dep" == "docker.service" ]] && sudo systemctl stop docker.socket 2>/dev/null
      sudo systemctl stop "$dep" || true
      parados+=("$dep")
    done
    sudo systemctl stop "$unit" || sudo umount -l "$where" || true
  fi
  sudo systemctl reset-failed "$unit" "$auto" 2>/dev/null || true
  sudo systemctl enable "$auto" &>/dev/null || true
  sudo systemctl restart "$auto" || return 1
  local rc=0
  timeout 40 ls "$where" > /dev/null 2>&1 || rc=1
  findmnt -rn -t cifs --mountpoint "$where" &>/dev/null || rc=1
  for dep in ${parados[@]+"${parados[@]}"}; do
    sudo systemctl reset-failed "$dep" 2>/dev/null || true
    sudo systemctl start "$dep" || true
  done
  return "$rc"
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
  # Sem --now: a montagem tem Requires= neste serviço, e pará-lo agora
  # desmontaria o compartilhamento (e pararia o Docker junto). Ele é um oneshot
  # sem processo; some no próximo boot.
  # No --now: the mount has Requires= on this service, and stopping it now would
  # unmount the share (and stop Docker with it). It is a oneshot with no
  # process; it is gone at next boot.
  sudo systemctl disable "$name" &>/dev/null || true
  sudo rm -f "$file"
  echo "$(msg removed) $file"
}

# ── Guardião / guard ─────────────────────────────────────────────────────────
#
# Um script pequeno, um serviço oneshot e um timer de 30 s. O script só mexe
# nas unidades .mount marcadas com GUARD_MARK e habilitadas. Fica gravado em
# GUARD_BIN para não depender deste wizard estar presente depois.
# A small script, a oneshot service and a 30 s timer. The script only touches
# .mount units marked with GUARD_MARK and enabled. It is written to GUARD_BIN so
# it does not depend on this wizard being around later.

GUARD_BIN="/usr/local/sbin/smb-wizard-guard"
GUARD_NAME="smb-wizard-guard"
GUARD_HOOKS="/etc/smb-wizard/after-mount.d"

conteudo_guardiao() {
  cat <<'GUARD'
#!/usr/bin/env bash
# smb-wizard-guard: gerado pelo smb-wizard.sh / generated by smb-wizard.sh
# https://github.com/rogercrocha/smb-wizard-for-linux
#
# Para cada montagem SMB no modo guardião (linha "# smb-wizard: guard" na
# unidade .mount, unidade habilitada):
#   - servidor fora do ar: não faz nada (o kernel reconecta sozinho quando ele
#     voltar; se não reconectar, a próxima regra resolve);
#   - desmontada com o servidor no ar: monta (com espera crescente entre
#     tentativas que falham, para não bloquear o IP por excesso de logins);
#   - montada mas sem responder, duas rodadas seguidas, com o servidor no ar:
#     desmonta (lazy) e monta de novo;
#   - depois, liga ou reinicia os serviços que dependem dela (drop-ins
#     10-smb-wizard-*.conf, ex.: docker.service), uma vez só por rodada, e roda
#     os ganchos executáveis de /etc/smb-wizard/after-mount.d/ com os pontos de
#     montagem que voltaram como argumentos.
# For each guard-mode SMB mount: mount it when its server answers, remount it if
# it stays stuck while the server is up, then start or restart its dependent
# services and run the after-mount hooks.

set -u
export LC_ALL=C

UNIT_DIR="/etc/systemd/system"
STATE="/run/smb-wizard-guard"
HOOKS="/etc/smb-wizard/after-mount.d"
MARK="# smb-wizard: guard"
PORT=445
STALE_RUNS=2
PROBE_SECS=10
BACKOFF_MAX=120

mkdir -p "$STATE"
exec 9>"$STATE/lock"
flock -n 9 || exit 0

now() { date +%s; }
alcanca() { timeout 3 bash -c "exec 3<>/dev/tcp/$1/$PORT" 2>/dev/null; }
montado() { findmnt -rn --mountpoint "$1" >/dev/null 2>&1; }
responde() { timeout -s KILL "$PROBE_SECS" stat -f -- "$1" >/dev/null 2>&1; }
chave() { printf '%s' "$1" | tr -c 'A-Za-z0-9._-' '_'; }

# dependentes <esc> -> serviços com drop-in do smb-wizard para esta montagem
dependentes() {
  local d
  for d in "$UNIT_DIR"/*.d/10-smb-wizard-"$1".conf; do
    [[ -f "$d" ]] || continue
    d="$(basename "$(dirname "$d")")"
    echo "${d%.d}"
  done
}

voltaram=()
declare -A servidor_falhou=()

for f in "$UNIT_DIR"/*.mount; do
  [[ -f "$f" ]] || continue
  grep -qxF "$MARK" "$f" || continue
  unit="$(basename "$f")"
  esc="${unit%.mount}"
  systemctl is-enabled -q "$unit" 2>/dev/null || continue

  what="$(grep -m1 '^What=' "$f" | cut -d= -f2-)"
  where="$(grep -m1 '^Where=' "$f" | cut -d= -f2-)"
  srv="${what#//}"; srv="${srv%%/*}"
  k="$(chave "$srv")"
  presa="$STATE/$esc.presa"

  [[ -n "${servidor_falhou[$srv]:-}" ]] && continue

  if montado "$where"; then
    if responde "$where"; then
      rm -f "$presa"
      continue
    fi
    if ! alcanca "$srv"; then
      rm -f "$presa"
      continue
    fi
    n=$(( $(cat "$presa" 2>/dev/null || echo 0) + 1 ))
    echo "$n" > "$presa"
    if (( n < STALE_RUNS )); then
      echo "$where: não responde com o servidor no ar ($n/$STALE_RUNS)"
      continue
    fi
    echo "$where: montagem presa; desmontando para montar de novo"
    umount -l "$where" || { echo "$where: umount falhou"; continue; }
    for _ in 1 2 3 4 5 6 7 8 9 10; do
      montado "$where" || break
      sleep 0.5
    done
  fi
  rm -f "$presa"

  # Dependentes ficam marcados até a montagem voltar, mesmo que leve várias rodadas.
  # Dependents stay flagged until the mount is back, even across several runs.
  while read -r dep; do
    [[ -n "$dep" ]] && echo "$dep" > "$STATE/dep-$(chave "$dep")"
  done < <(dependentes "$esc")

  alcanca "$srv" || continue

  # Espera crescente por servidor: 30 s, 60 s, 120 s... até BACKOFF_MAX.
  # Per-server growing backoff: 30 s, 60 s, 120 s... up to BACKOFF_MAX.
  proxima="$(cat "$STATE/srv-$k.proxima" 2>/dev/null || echo 0)"
  (( $(now) >= proxima )) || continue

  # Pasta vazia e imutável: com o share fora, nada grava no disco local por engano.
  # Empty, immutable directory: with the share away nothing writes to local disk by mistake.
  if [[ -d "$where" && -z "$(ls -A "$where" 2>/dev/null)" ]] && command -v chattr >/dev/null; then
    chattr +i "$where" 2>/dev/null || true
  fi

  systemctl reset-failed "$unit" 2>/dev/null || true
  if systemctl start "$unit" 2>/dev/null && montado "$where"; then
    echo "$where: montado"
    rm -f "$STATE/srv-$k.proxima" "$STATE/srv-$k.espera"
    voltaram+=("$where")
  else
    espera="$(cat "$STATE/srv-$k.espera" 2>/dev/null || echo 15)"
    espera=$(( espera * 2 )); (( espera > BACKOFF_MAX )) && espera=$BACKOFF_MAX
    echo "$espera" > "$STATE/srv-$k.espera"
    echo $(( $(now) + espera )) > "$STATE/srv-$k.proxima"
    echo "$where: ainda não montou; nova tentativa em ${espera}s"
    servidor_falhou[$srv]=1
  fi
done

# Serviços dependentes: só quando todas as montagens de que dependem estão de pé.
# Dependent services: only once every mount they depend on is up.
for marca in "$STATE"/dep-*; do
  [[ -f "$marca" ]] || continue
  dep="$(cat "$marca")"
  [[ -n "$dep" && -d "$UNIT_DIR/$dep.d" ]] || { rm -f "$marca"; continue; }

  pronto=1
  for d in "$UNIT_DIR/$dep.d"/10-smb-wizard-*.conf; do
    [[ -f "$d" ]] || continue
    w="$(grep -m1 '^RequiresMountsFor=' "$d" | cut -d= -f2-)"
    [[ -n "$w" ]] || continue
    if ! montado "$w" || ! responde "$w"; then pronto=0; break; fi
  done
  (( pronto == 1 )) || continue

  if systemctl is-active -q "$dep"; then
    echo "$dep: reiniciando (a montagem voltou)"
    systemctl restart "$dep" || echo "$dep: restart falhou"
  else
    echo "$dep: ligando (a montagem voltou)"
    systemctl reset-failed "$dep" 2>/dev/null || true
    systemctl start "$dep" || echo "$dep: start falhou"
  fi
  rm -f "$marca"
done

if (( ${#voltaram[@]} > 0 )) && [[ -d "$HOOKS" ]]; then
  for h in "$HOOKS"/*; do
    [[ -f "$h" && -x "$h" ]] || continue
    echo "gancho: $h"
    timeout 300 "$h" "${voltaram[@]}" || echo "gancho falhou: $h"
  done
fi
exit 0
GUARD
}

# instalar_guardiao: grava (ou atualiza) o script, o serviço e o timer.
instalar_guardiao() {
  echo "$(msg guard_installing) $GUARD_BIN"
  conteudo_guardiao | sudo tee "$GUARD_BIN" > /dev/null
  sudo chown root:root "$GUARD_BIN"
  sudo chmod 755 "$GUARD_BIN"

  sudo tee "$UNIT_DIR/$GUARD_NAME.service" > /dev/null <<EOF
[Unit]
Description=smb-wizard guard: keep SMB mounts up

[Service]
Type=oneshot
ExecStart=$GUARD_BIN
TimeoutStartSec=15min
EOF

  sudo tee "$UNIT_DIR/$GUARD_NAME.timer" > /dev/null <<EOF
[Unit]
Description=smb-wizard guard: check SMB mounts every 30 s

[Timer]
OnBootSec=20s
OnUnitInactiveSec=30s
AccuracySec=1s

[Install]
WantedBy=timers.target
EOF
  sudo chmod 644 "$UNIT_DIR/$GUARD_NAME.service" "$UNIT_DIR/$GUARD_NAME.timer"

  if [[ ! -d "$GUARD_HOOKS" ]]; then
    sudo mkdir -p "$GUARD_HOOKS"
    sudo tee "$GUARD_HOOKS/README" > /dev/null <<'EOF'
Executáveis aqui rodam (como root) depois que o smb-wizard-guard monta ou
remonta algo, com os pontos de montagem que voltaram como argumentos.
Executables here run (as root) after smb-wizard-guard mounts or remounts
something, with the mount points that came back as arguments.
EOF
  fi

  sudo systemctl daemon-reload
  sudo systemctl enable --now "$GUARD_NAME.timer" > /dev/null 2>&1 || true
  echo "$(msg guard_installed) $GUARD_NAME.timer"
}

# remover_guardiao_se_ocioso: sem nenhuma unidade marcada, o guardião sai.
remover_guardiao_se_ocioso() {
  local f
  for f in "$UNIT_DIR"/*.mount; do
    [[ -f "$f" ]] && grep -qxF "$GUARD_MARK" "$f" && return 0
  done
  [[ -f "$UNIT_DIR/$GUARD_NAME.timer" ]] || return 0
  msg guard_removing; echo
  sudo systemctl disable --now "$GUARD_NAME.timer" &>/dev/null || true
  sudo rm -f "$UNIT_DIR/$GUARD_NAME.timer" "$UNIT_DIR/$GUARD_NAME.service" "$GUARD_BIN"
  sudo systemctl daemon-reload
}

# ── Permissões / permissions ─────────────────────────────────────────────────
#
# Com noperm o cliente não confere permissão nenhuma: file_mode/dir_mode viram
# só aparência e qualquer processo da máquina lê e grava no share com a conta
# SMB da montagem. O padrão agora é dar a montagem a um usuário (uid/gid, 0660
# e 0770) e deixar o kernel conferir; o root continua passando.
# With noperm the client checks nothing: file_mode/dir_mode are cosmetic and
# every process on the machine reads and writes the share with the mount's SMB
# account. The default now gives the mount to one user (uid/gid, 0660 and 0770)
# and lets the kernel check; root still gets through.

# dono_padrao -> quem rodou o sudo (ou o usuário atual, se não for root)
dono_padrao() {
  if [[ -n "${SUDO_USER:-}" && "${SUDO_USER}" != "root" ]]; then
    echo "$SUDO_USER"
  elif [[ "$(id -u)" != "0" ]]; then
    id -un
  fi
}

# opcoes_permissao <usuario|""> -> trecho de Options=
opcoes_permissao() {
  local u="$1"
  if [[ -z "$u" ]]; then
    echo "file_mode=0666,dir_mode=0777,noperm"
  else
    echo "uid=$(id -u "$u"),gid=$(id -g "$u"),forceuid,forcegid,file_mode=0660,dir_mode=0770"
  fi
}

# trocar_permissao <options> <usuario|""> -> options com as permissões trocadas
trocar_permissao() {
  local opts="$1" u="$2" o out=""
  local -a partes
  IFS=',' read -r -a partes <<< "$opts"
  for o in "${partes[@]}"; do
    case "$o" in
      uid=*|gid=*|forceuid|forcegid|noforceuid|noforcegid|file_mode=*|dir_mode=*|noperm|perm|"") ;;
      *) out="${out:+$out,}$o" ;;
    esac
  done
  echo "$out,$(opcoes_permissao "$u")"
}

# descrever_permissao <options> -> texto curto
descrever_permissao() {
  local opts="$1" uid
  if [[ ",$opts," == *,noperm,* ]]; then
    msg perm_all
    return
  fi
  uid="$(grep -oE '(^|,)uid=[0-9]+' <<< "$opts" | grep -oE '[0-9]+' || true)"
  if [[ -n "$uid" ]]; then
    echo "$(msg perm_user) $(id -nu "$uid" 2>/dev/null || echo "uid $uid") (0660/0770)"
  else
    echo "root (0660/0770)"
  fi
}

# perguntar_dono -> MOUNT_OWNER ("" = todos)
perguntar_dono() {
  local padrao u=""
  padrao="$(dono_padrao)"
  echo
  msg owner_q; echo
  local labels=()
  [[ -n "$padrao" ]] && labels+=("$(msg owner_opt_me) $padrao $(msg owner_opt_me2)")
  labels+=("$(msg owner_opt_other)" "$(msg owner_opt_all)")
  menu_select "${labels[@]}"
  local idx="$SELECTED_INDEX"
  [[ -z "$padrao" ]] && (( idx > 0 )) && idx=$((idx + 1))
  case "$idx" in
    1) MOUNT_OWNER="$padrao" ;;
    2)
      while true; do
        read -rp "$(msg ask_owner_user)" u
        # Só nome de usuário: o id aceitaria um número como uid ("2" viraria bin).
        # User names only: id would take a number as a uid ("2" would become bin).
        [[ "$u" =~ ^[a-z_][a-z0-9_.-]*$ ]] && getent passwd "$u" &>/dev/null && break
        echo "$(msg owner_unknown) $u"
      done
      MOUNT_OWNER="$u"
      ;;
    3) MOUNT_OWNER="" ;;
    *) MOUNT_OWNER="$padrao" ;;
  esac
}

# remontar_montagens <unit_file...>
# Desmonta e monta de novo sem derrubar nada por engano: para antes os serviços
# dependentes (RequiresMountsFor), usa umount -l (não trava com share morto nem
# com arquivo aberto) e no fim religa os serviços e roda os ganchos.
# Unmounts and mounts again: stops dependent services first, uses umount -l
# (never hangs on a dead share or an open file), then starts the services
# again and runs the after-mount hooks.
remontar_montagens() {
  local f unit where dep d i
  local servicos=() parados=() voltaram=()
  for f in "$@"; do
    unit="$(basename "$f")"
    for dep in $(listar_dependencias "${unit%.mount}"); do
      for d in ${servicos[@]+"${servicos[@]}"}; do [[ "$d" == "$dep" ]] && continue 2; done
      servicos+=("$dep")
    done
  done

  msg remount_title; echo
  for dep in ${servicos[@]+"${servicos[@]}"}; do
    if systemctl is-active -q "$dep"; then
      echo "$(msg remount_stop) $dep"
      # O socket do Docker religaria o serviço no meio da remontagem.
      # Docker's socket would start the service again mid-remount.
      [[ "$dep" == "docker.service" ]] && sudo systemctl stop docker.socket 2>/dev/null
      sudo systemctl stop "$dep" || true
      parados+=("$dep")
    fi
  done

  for f in "$@"; do
    unit="$(basename "$f")"
    where="$(grep -m1 '^Where=' "$f" | cut -d= -f2-)"
    if findmnt -rn -t cifs --mountpoint "$where" &>/dev/null; then
      sudo umount -l "$where" || true
      for i in 1 2 3 4 5 6 7 8 9 10; do
        findmnt -rn -t cifs --mountpoint "$where" &>/dev/null || break
        sleep 0.5
      done
    fi
    sudo systemctl reset-failed "$unit" 2>/dev/null || true
    if sudo systemctl start "$unit"; then
      echo "$(msg remount_ok) $where"
      voltaram+=("$where")
    else
      echo "$(msg remount_fail) $where"
    fi
  done

  for dep in ${parados[@]+"${parados[@]}"}; do
    echo "$(msg remount_start) $dep"
    sudo systemctl reset-failed "$dep" 2>/dev/null || true
    sudo systemctl start "$dep" || true
  done

  if (( ${#voltaram[@]} > 0 )) && [[ -d "$GUARD_HOOKS" ]]; then
    for d in "$GUARD_HOOKS"/*; do
      [[ -f "$d" && -x "$d" ]] || continue
      sudo timeout 300 "$d" "${voltaram[@]}" || true
    done
  fi
}

# gravar_opcoes <unit_file> <options>
# Troca a linha Options= sem sed: nomes escapados pelo systemd (\x2d) têm
# barra invertida, e o sed a interpretaria na substituição (\x2d vira "-").
# Replaces the Options= line without sed: systemd-escaped names (\x2d) carry a
# backslash, which sed would interpret in the replacement (\x2d becomes "-").
gravar_opcoes() {
  local f="$1" novo
  novo="$(OPTS="$2" awk '/^Options=/ { print "Options=" ENVIRON["OPTS"]; next } { print }' "$f")"
  printf '%s\n' "$novo" | sudo tee "$f" > /dev/null
}

# liberar_pasta <mountpoint>: tira o +i posto pelo guardião (para rmdir/mv).
liberar_pasta() {
  command -v chattr &>/dev/null || return 0
  mountpoint -q "$1" 2>/dev/null && return 0
  sudo chattr -i "$1" 2>/dev/null || true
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
# se ordenam depois dele. Atenção: RequiresMountsFor não é só ordem, ele implica
# Requires=. Parar ou reiniciar a montagem com systemctl para o Docker junto, e
# se a montagem falha no boot o Docker não sobe. No modo guardião isso é
# desejado (contêiner nenhum grava na pasta vazia do cartão) e o guardião religa
# ou reinicia o serviço depois que a montagem volta.
# Ordering docker.service behind the mount already covers compose projects,
# which order themselves after it. Note: RequiresMountsFor is not just ordering,
# it implies Requires=. Stopping or restarting the mount through systemctl stops
# Docker too, and if the mount fails at boot Docker does not start. In guard
# mode that is wanted (no container writes into the empty local directory) and
# the guard starts or restarts the service once the mount is back.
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
# escolher_modo_boot [com_cancelar] -> BOOT_MODE (1-4; 0 = cancelado)
# O guardião aparece primeiro por ser o recomendado; a numeração interna dos
# modos não muda, para as unidades já gravadas continuarem valendo.
# The guard is listed first as the recommended choice; the internal mode
# numbers stay the same so already-written units keep their meaning.
escolher_modo_boot() {
  local labels=(
    "$(msg boot_opt_guard)"
    "$(msg boot_opt_nowait)"
    "$(msg boot_opt_wait)"
    "$(msg boot_opt_require)"
    "$(t 'Sob demanda: conecta só quando a pasta é aberta (notebook, Steam Deck, quem sai de casa)' 'On demand: connects only when the folder is opened (laptop, Steam Deck, anything that leaves home)')"
  )
  [[ -n "${1:-}" ]] && labels+=("$(msg cancel)")
  menu_select "${labels[@]}"
  case "$SELECTED_INDEX" in
    1) BOOT_MODE=4 ;;
    2) BOOT_MODE=1 ;;
    3) BOOT_MODE=2 ;;
    4) BOOT_MODE=3 ;;
    5) BOOT_MODE=5 ;;
    *) BOOT_MODE=0 ;;
  esac
}

perguntar_opcoes_boot() {
  local fluxo="${1:-manual}"
  echo
  msg boot_q; echo
  escolher_modo_boot
  (( BOOT_MODE >= 1 )) || BOOT_MODE=4

  MOUNT_TIMEOUT=30
  DEP_SERVICES=""
  WAIT_DEADLINE=0
  (( BOOT_MODE > 1 )) || return 0

  if (( BOOT_MODE == 5 )); then
    echo
    say "A pasta conecta na primeira vez que alguém a abrir e se solta depois de 10 minutos sem uso. Fora de casa, abrir a pasta só demora alguns segundos e dá erro, sem travar nada." \
        "The folder connects the first time someone opens it and lets go after 10 idle minutes. Away from home, opening it just takes a few seconds and fails, without hanging anything."
    # Sem serviços dependentes: um Requires= na montagem faria o serviço falhar
    # toda vez que o computador estivesse fora de casa.
    # No dependent services: a Requires= on the mount would make the service
    # fail every time the computer is away from home.
    return 0
  elif (( BOOT_MODE == 4 )); then
    echo
    msg guard_hint1
    msg guard_hint2
    msg guard_hint3
  fi
  if (( BOOT_MODE == 4 )); then
    if [[ "$fluxo" == "auto" ]]; then
      perguntar_dependencias_simples
    else
      escolher_dependencias
    fi
    return 0
  fi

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
        liberar_pasta "$mountpoint"
        # "pasta/." não funciona com mv; mover cada item, inclusive ocultos.
        # "dir/." does not work with mv; move each entry, hidden ones included.
        sudo find "$mountpoint" -mindepth 1 -maxdepth 1 -exec mv -t "$local_backup"/ {} +
        echo "$(msg moved_to) $local_backup"
        ;;
      2) msg warn_proceed; echo ;;
      *) msg aborted; echo; return 1 ;;
    esac
  fi

  echo "$(msg creating_mp) $mountpoint"
  sudo mkdir -p "$mountpoint"
  # Guardião: pasta vazia imutável, para nada gravar no disco local sem o share.
  # Guard: immutable empty directory, so nothing lands on local disk without the share.
  if (( boot_mode == 4 )) && [[ -z "$(ls -A "$mountpoint" 2>/dev/null)" ]] \
     && command -v chattr &>/dev/null; then
    sudo chattr +i "$mountpoint" 2>/dev/null || true
  fi

  # Sem usuário = pasta aberta a visitantes: monta com "guest", sem credencial.
  # No user = folder open to guests: mounted with "guest", no credentials file.
  local cred_opt="credentials=$cred_file"
  if [[ -z "$username" ]]; then
    cred_opt="guest"
  else
    echo "$(msg creating_cred) $cred_file"
    msg writing_cred; echo
    gravar_credencial "$cred_file" "$username" "$password" "$domain"
  fi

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
    "$cred_opt,vers=$smbver,iocharset=utf8,$(opcoes_permissao "${MOUNT_OWNER-$(dono_padrao)}"),_netdev" \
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
  if ! ligar_unidade "$unit_file"; then
    echo
    msg enable_failed; echo
    sudo systemctl status "${unit_name}.mount" --no-pager || true
    echo
    local rollback=""
    if [[ -n "${PROV_AUTO_ROLLBACK:-}" ]]; then
      rollback=y
    else
      read -rp "$(msg rollback_q)" rollback
    fi
    rollback="${rollback:-y}"
    if [[ "$rollback" == "y" || "$rollback" == "Y" ]]; then
      msg rollback_doing; echo
      sudo systemctl disable "${unit_name}.mount" 2>/dev/null || true
      sudo systemctl disable --now "${unit_name}.automount" 2>/dev/null || true
      sudo rm -f "$unit_file" "$cred_file" "$(automount_de "$unit_file")"
      [[ -n "$wait_unit" ]] && remover_unidade_espera "$unit_name" > /dev/null
      sudo systemctl daemon-reload
      sudo systemctl reset-failed "${unit_name}.mount" 2>/dev/null || true
      liberar_pasta "$mountpoint"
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

  if (( boot_mode == 4 )); then
    echo
    instalar_guardiao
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
  perguntar_dono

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
  echo "$(msg sum_owner)$(descrever_permissao "$(opcoes_permissao "$MOUNT_OWNER")")"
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

  if (( BOOT_MODE == 2 || BOOT_MODE == 3 )); then
    echo
    verificar_wait_online
  fi

  provisionar_montagem \
    "$SERVER" "$SHARE" "$MOUNTPOINT" "$USERNAME" "$PASSWORD" "$DOMAIN" \
    "$SMB_VERSION" "$BOOT_MODE" "$MOUNT_TIMEOUT" "$WAIT_DEADLINE" "$DEP_SERVICES" \
    || return

  echo
  linha_ok "$(msg success)"
  anotar "$(linha_ok "$(t "Criada: //$SERVER/$SHARE em $MOUNTPOINT" "Created: //$SERVER/$SHARE at $MOUNTPOINT")")"
  if [[ -z "$(timeout 40 find "$MOUNTPOINT" -mindepth 1 -maxdepth 1 2>/dev/null | head -n 1)" ]]; then
    diagnosticar_vazia "$SERVER" "$SHARE" "$USERNAME" "$PASSWORD" "$DOMAIN"
  fi
  como_conferir "$(unidade_de "$MOUNTPOINT")"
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

# detectar_prefixo_rede -> define SCAN_PREFIX ("192.168.1"), SCAN_SELF_IP, SCAN_PLEN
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
  out="$(PASSWD="$pass" timeout 20 smbclient "${args[@]}" ${SMBC_EXTRA[@]+"${SMBC_EXTRA[@]}"} 2>&1)" || rc=$?
  # Aparelho antigo que só fala SMB 1.0: o smbclient atual recusa por padrão.
  # Tenta de novo aceitando o 1.0 e, se der certo, lembra para o resto.
  # Old device that only speaks SMB 1.0: today's smbclient refuses it by
  # default. Try again allowing 1.0 and, if it works, remember it.
  if (( rc != 0 && ${#SMBC_EXTRA[@]} == 0 )) && smb1_suspeito "$out"; then
    local out1="" rc1=0
    out1="$(PASSWD="$pass" timeout 20 smbclient "${args[@]}" --option='client min protocol=NT1' 2>&1)" || rc1=$?
    if (( rc1 == 0 )); then
      SMBC_EXTRA=(--option='client min protocol=NT1'); SMB1_SERVIDOR=1
      out="$out1"; rc=0
    fi
  fi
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

SMBC_EXTRA=()
SMB1_SERVIDOR=0
VERSAO_ESCOLHIDA=""
VERSAO_OK=""

# smb1_suspeito <saída do smbclient> -> 0 se o erro é de versão do protocolo
smb1_suspeito() {
  [[ "$1" == *"protocol negotiation failed"* || "$1" == *NT_STATUS_INVALID_NETWORK_RESPONSE* \
     || "$1" == *NT_STATUS_NOT_SUPPORTED* ]]
}

# erro_de_versao <texto> -> 0 se a montagem falhou pela versão do SMB, não
# pela senha: error(95) "Operation not supported" e error(112) "Host is down"
# são o que o kernel diz quando o aparelho não fala a versão pedida.
# erro_de_versao <text> -> 0 if the mount failed over the SMB version, not the
# password: error(95) and error(112) are what the kernel says when the device
# does not speak the requested version.
erro_de_versao() {
  [[ "$1" == *"error(95)"* || "$1" == *"error(112)"* || "$1" == *"Operation not supported"* \
     || "$1" == *"Host is down"* ]]
}

# testar_versoes <servidor> <share> <usuário|""> <senha> <domínio> -> VERSAO_OK
# Monta numa pasta temporária com cada versão, da mais nova à mais velha, e
# para na primeira que funcionar. Só é chamada quando o erro foi de versão:
# com senha errada, cada tentativa contaria como login errado no NAS.
# Mounts on a temporary folder with each version, newest first, and stops at
# the first that works. Only called when the error was about the version: with
# a wrong password each try would count as a failed login on the NAS.
testar_versoes() {
  local srv="$1" sh="$2" u="$3" p="$4" d="$5" dir cred="" auth v
  VERSAO_OK=""
  dir="$(sudo mktemp -d /run/smb-wizard-teste-XXXXXX)" || return 1
  if [[ -n "$u" ]]; then
    cred="$dir.cred"
    gravar_credencial "$cred" "$u" "$p" "$d"
    auth="credentials=$cred"
  else
    auth="guest"
  fi
  for v in 3.1.1 3.0 2.1 2.0 1.0; do
    if sudo timeout 25 mount -t cifs "//$srv/$sh" "$dir" -o "$auth,vers=$v" &>/dev/null; then
      VERSAO_OK="$v"
      sudo umount "$dir" 2>/dev/null || sudo umount -l "$dir" 2>/dev/null || true
      break
    fi
  done
  sudo rmdir "$dir" 2>/dev/null || true
  [[ -n "$cred" ]] && sudo rm -f "$cred"
  [[ -n "$VERSAO_OK" ]]
}

# aceitar_smb1 -> 0 se a pessoa aceitou conectar com o SMB 1.0
aceitar_smb1() {
  echo
  linha_aviso "$(t 'Este aparelho só funciona com a versão 1.0 do SMB.' 'This device only works with SMB version 1.0.')"
  say "    Ela é antiga e não tem as proteções de hoje (foi a porta do vírus WannaCry, em 2017)." \
      "    It is old and lacks today's protections (it was the door for the WannaCry virus, in 2017)."
  say "    O melhor é ligar o SMB2 ou SMB3 no painel do aparelho, se ele tiver essa opção." \
      "    Best is to turn on SMB2 or SMB3 in the device's admin page, if it has that option."
  sim_nao "Conectar assim mesmo com o SMB 1.0?" "Connect with SMB 1.0 anyway?" n
}

# diagnosticar_vazia <servidor> <share> <usuário|""> <senha> <domínio>
# A pasta conectou e abriu vazia. Pergunta ao próprio NAS o que ele mostra ali
# para o mesmo usuário e explica o motivo provável, em vez de só dizer sucesso.
# The folder connected and opened empty. Asks the NAS itself what it shows there
# for the same user and explains the likely reason, instead of just "success".
diagnosticar_vazia() {
  local srv="$1" sh="$2" u="$3" p="$4" d="$5" out="" n auth=(-N)
  if [[ -n "$u" ]]; then auth=(-U "$u"); [[ -n "$d" ]] && auth+=(-W "$d"); fi
  if command -v smbclient &>/dev/null; then
    out="$(PASSWD="$p" timeout 20 smbclient "//$srv/$sh" "${auth[@]}" ${SMBC_EXTRA[@]+"${SMBC_EXTRA[@]}"} -c ls 2>&1 || true)"
  fi
  n="$(awk '/^  / && $1 != "." && $1 != ".." { k++ } END { print k + 0 }' <<< "$out")"
  if [[ "$out" == *NT_STATUS_ACCESS_DENIED* ]]; then
    linha_aviso "$(t "$sh abriu vazia: no NAS, $( [[ -n "$u" ]] && echo "o usuário $u" || echo 'o visitante') não tem permissão de leitura nela." \
                     "$sh opened empty: on the NAS, $( [[ -n "$u" ]] && echo "user $u" || echo 'the guest') has no read permission on it.")"
    say "      No painel do NAS, dê permissão de leitura nesta pasta (no Synology: Painel de Controle > Pasta compartilhada > Editar > Permissões)." \
        "      In the NAS's admin page, give read permission on this folder (on Synology: Control Panel > Shared Folder > Edit > Permissions)."
  elif (( n > 0 )); then
    linha_aviso "$(t "$sh abriu vazia aqui, mas o NAS mostra $n itens nela." "$sh opened empty here, but the NAS shows $n items in it.")"
    say "      Use \"Verificar e consertar\" para reconectar. Se continuar vazia, confira as permissões das subpastas no NAS." \
        "      Use \"Check and fix\" to reconnect. If it stays empty, check the subfolders' permissions on the NAS."
  else
    linha_aviso "$(t "$sh abriu vazia." "$sh opened empty.")"
    say "      O NAS também não mostra nada nela. Ou a pasta está mesmo vazia, ou $( [[ -n "$u" ]] && echo "o usuário $u" || echo 'o visitante') não enxerga o que há dentro." \
        "      The NAS shows nothing in it either. Either the folder really is empty, or $( [[ -n "$u" ]] && echo "user $u" || echo 'the guest') cannot see what is inside."
    say "      Se você esperava arquivos aí: confira se é a pasta certa e, no painel do NAS, as permissões de leitura desse usuário nela." \
        "      If you expected files there: check it is the right folder and, in the NAS's admin page, that user's read permissions on it."
  fi
}

# como_conferir <unit_file .mount> ...: o comando real para ver cada pasta
# depois, com o nome da unidade escrito por extenso e entre aspas simples (os
# nomes escapados pelo systemd têm barra invertida, como \x2d). Nada de
# variável do terminal, que some quando ele fecha.
# como_conferir <unit_file .mount> ...: the real command to check each folder
# later, with the unit name spelled out in single quotes (systemd-escaped names
# carry backslashes, like \x2d). No shell variables, which vanish on close.
como_conferir() {
  local f u
  (( $# > 0 )) || return 0
  echo
  say "Para conferir depois, num terminal:" "To check later, in a terminal:"
  for f in "$@"; do
    u="$(basename "$f")"
    (( $(unit_boot_mode "$f") == 5 )) && u="$(basename "$(automount_de "$f")")"
    comando_txt "systemctl status '$u'"
    anotar "$(comando_txt "systemctl status '$u'")"
  done
  say "  Ou abra o smb-wizard de novo e escolha \"Ver minhas pastas conectadas\"." \
      "  Or open smb-wizard again and choose \"See my connected folders\"."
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
  perguntar_dono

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
  echo "$(msg sum_owner)$(descrever_permissao "$(opcoes_permissao "$MOUNT_OWNER")")"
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

  if (( BOOT_MODE == 2 || BOOT_MODE == 3 )); then
    echo
    verificar_wait_online
  fi

  local ok=0 total=${#chosen[@]} feitas=()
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
      feitas+=("$(unidade_de "$mp")")
    fi
  done

  echo
  echo "$(msg auto_done) $ok/$total"
  anotar "$(linha_ok "$(msg auto_done) $ok/$total")"
  como_conferir ${feitas[@]+"${feitas[@]}"}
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
    # Só as credenciais das montagens listadas: outras /etc/samba-cred*.cred
    # podem pertencer a montagens que não são deste wizard.
    # Only the listed mounts' credentials: other /etc/samba-cred*.cred files
    # may belong to mounts this wizard does not manage.
    SELECTED_CREDS=("${CREDS[@]}")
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

  remover_selecionadas
  local w
  for w in "${SELECTED_WHERES[@]}"; do anotar "$(linha_ok "$(t "Removida: $w" "Removed: $w")")"; done
}

# remover_selecionadas: apaga o que está em SELECTED_UNITS, SELECTED_WHERES e
# SELECTED_CREDS. Quem chama já confirmou.
# remover_selecionadas: deletes what is in SELECTED_UNITS, SELECTED_WHERES and
# SELECTED_CREDS. The caller has already confirmed.
remover_selecionadas() {
  local mountpoint unit_file cred_file UNIT_NAME auto dep ativos=()
  # Os serviços que dependem das pastas (ex.: Docker) deixam de depender ANTES
  # de desmontar: com o RequiresMountsFor ainda lá, parar a montagem pararia o
  # Docker e todos os contêineres junto. No fim, o que estava ligado e caiu
  # mesmo assim é religado.
  # Dependent services (e.g. Docker) stop depending on the folders BEFORE the
  # unmount: with RequiresMountsFor still in place, stopping the mount would stop
  # Docker and every container with it. At the end, whatever was running and
  # went down anyway is started again.
  for unit_file in "${SELECTED_UNITS[@]}"; do
    UNIT_NAME="$(basename "$unit_file")"
    for dep in $(listar_dependencias "${UNIT_NAME%.mount}"); do
      systemctl is-active -q "$dep" && [[ " ${ativos[*]-} " != *" $dep "* ]] && ativos+=("$dep")
    done
  done
  msg deps_removing; echo
  for unit_file in "${SELECTED_UNITS[@]}"; do
    UNIT_NAME="$(basename "$unit_file")"
    remover_dependencias "${UNIT_NAME%.mount}"
  done
  sudo systemctl daemon-reload

  # A .automount sai primeiro: com ela de pé, desmontar só a faria montar de novo.
  # The .automount goes first: while it is up, unmounting would just remount.
  for unit_file in "${SELECTED_UNITS[@]}"; do
    auto="$(automount_de "$unit_file")"
    [[ -f "$auto" ]] || continue
    sudo systemctl disable --now "$(basename "$auto")" 2>/dev/null || true
    sudo rm -f "$auto"
    echo "$(msg removed) $auto"
  done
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

  remover_guardiao_se_ocioso

  msg removing_dirs; echo
  for mountpoint in "${SELECTED_WHERES[@]}"; do
    liberar_pasta "$mountpoint"
    sudo rmdir "$mountpoint" 2>/dev/null \
      && echo "$(msg removed) $mountpoint" \
      || echo "$(msg ignored_dir) $mountpoint"
  done

  msg reloading; echo
  sudo systemctl daemon-reload
  sudo systemctl reset-failed

  for dep in ${ativos[@]+"${ativos[@]}"}; do
    systemctl is-active -q "$dep" && continue
    echo "$(msg remount_start) $dep"
    sudo systemctl start "$dep" || true
  done

  echo
  msg remove_done; echo
}

# ╔══════════════════════════════════════════════════════════════╗
# ║  5. EDITAR MONTAGEM                                          ║
# ╚══════════════════════════════════════════════════════════════╝

# editar_montagem [unit_file] [campo]
# Sem argumentos, pergunta a montagem e o campo. O assistente passa a montagem
# já escolhida (e às vezes o campo) e pula essas perguntas.
# With no arguments it asks for the mount and the field. The wizard passes the
# mount it already picked (and sometimes the field) and skips those questions.
editar_montagem() {
  local PRE_UNIT="${1:-}" PRE_FIELD="${2:-}"
  coletar_montagens
  local n=${#UNIT_FILES[@]}

  if [[ ${#UNIT_FILES[@]} -eq 0 ]]; then
    echo
    msg no_mounts; echo
    return
  fi

  if [[ -n "$PRE_UNIT" ]]; then
    local k
    SELECTED_INDEX=0
    for k in "${!UNIT_FILES[@]}"; do
      [[ "${UNIT_FILES[$k]}" == "$PRE_UNIT" ]] && SELECTED_INDEX=$((k + 1))
    done
    (( SELECTED_INDEX > 0 )) || { msg invalid_opt; echo; return; }
  else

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

  local FIELD
  if [[ -n "$PRE_FIELD" ]]; then
    FIELD="$PRE_FIELD"
  else
    echo
    msg edit_what; echo
    menu_select \
      "$(msg edit_opt_creds)" \
      "$(msg edit_opt_smbver)" \
      "$(msg edit_opt_boot)" \
      "$(msg edit_opt_deps)" \
      "$(msg edit_opt_perm)" \
      "$(msg cancel)"
    FIELD="$SELECTED_INDEX"
  fi
  if (( FIELD == 0 || FIELD == 6 )); then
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
      gravar_credencial "$TARGET_CRED" "$USERNAME" "$PASSWORD" "$DOMAIN"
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
      escolher_modo_boot com_cancelar
      NEW_MODE="$BOOT_MODE"
      if (( NEW_MODE == 0 )); then
        msg cancelled; echo
        return
      fi

      NEW_TMO=30
      NEW_DEADLINE=0
      if (( NEW_MODE == 5 )); then
        echo
        say "A pasta passa a conectar só quando alguém a abrir. Se ela estiver conectada agora, eu a solto e religo assim, parando e voltando os programas que dependem dela." \
            "The folder will connect only when someone opens it. If it is connected now, I let it go and switch it over, stopping and restarting the programs that depend on it."
        local deps_atuais; deps_atuais="$(listar_dependencias "${UNIT_NAME%.mount}")"
        if [[ -n "$deps_atuais" ]]; then
          say "Estes programas deixam de esperar por ela, para não falharem fora de casa: $deps_atuais" \
              "These programs stop waiting for it, so they do not fail away from home: $deps_atuais"
          remover_dependencias "${UNIT_NAME%.mount}"
        fi
      elif (( NEW_MODE == 4 )); then
        echo
        msg guard_hint1
        msg guard_hint2
        msg guard_hint3
      elif (( NEW_MODE > 1 )); then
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

      if (( NEW_MODE == 2 || NEW_MODE == 3 )); then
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
      # Trocar só o modo não pede remontar: vale a partir de agora e no boot.
      # Switching only the mode needs no remount: it applies from now and at boot.
      REMOUNT=0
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
    5)
      local CUR_OPTS NEW_OPTS
      CUR_OPTS="$(grep -m1 '^Options=' "$TARGET_UNIT" | cut -d= -f2-)"
      echo
      echo "$(msg current_perm) $(descrever_permissao "$CUR_OPTS")"
      perguntar_dono
      NEW_OPTS="$(trocar_permissao "$CUR_OPTS" "$MOUNT_OWNER")"
      echo "$(msg generating) $TARGET_UNIT"
      gravar_opcoes "$TARGET_UNIT" "$NEW_OPTS"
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
    if [[ "$(unit_boot_mode "$TARGET_UNIT")" == 5 ]]; then
      if ligar_unidade "$TARGET_UNIT"; then
        linha_ok "$(t 'Sob demanda ligado; a pasta abriu e conectou.' 'On demand is on; the folder opened and connected.')"
      else
        linha_aviso "$(t 'Sob demanda ligado, mas a pasta não conectou agora (o NAS está fora de alcance?).' 'On demand is on, but the folder did not connect now (is the NAS out of reach?).')"
      fi
    else
      sudo systemctl enable "$UNIT_NAME" || true
    fi
    if [[ "$(unit_boot_mode "$TARGET_UNIT")" == 4 ]]; then
      instalar_guardiao
    else
      remover_guardiao_se_ocioso
    fi
  fi

  # remontar_montagens para e religa os dependentes; um restart direto da
  # montagem pararia o Docker (Requires=) e o deixaria parado.
  # remontar_montagens stops and restarts dependents; restarting the mount
  # directly would stop Docker (Requires=) and leave it down.
  if (( REMOUNT == 1 )) && findmnt -rn --mountpoint "$TARGET_WHERE" &>/dev/null; then
    remontar_montagens "$TARGET_UNIT"
  fi

  # Pelo assistente (campo já escolhido), sem o status técnico da unidade.
  # From the wizard (field preselected), without the unit's technical status.
  if [[ -z "$PRE_FIELD" ]]; then
    msg unit_status; echo
    sudo systemctl status "$UNIT_NAME" --no-pager || true
  fi

  echo
  msg edit_done; echo
  anotar "$(linha_ok "$(t "Alterada: $TARGET_WHERE" "Changed: $TARGET_WHERE")")"
}

# ╔══════════════════════════════════════════════════════════════╗
# ║  MENU PRINCIPAL                                              ║
# ╚══════════════════════════════════════════════════════════════╝

# ╔══════════════════════════════════════════════════════════════╗
# ║  LINHA DE COMANDO / COMMAND LINE                             ║
# ╚══════════════════════════════════════════════════════════════╝

# converter_todas_guardiao: passa todas as montagens SMB para o modo 4 sem
# desmontar nada. Para quem já tem montagens nos modos de espera e quer o
# guardião de uma vez (sudo ./smb-wizard.sh --guard-all).
# converter_todas_guardiao: switches every SMB mount to mode 4 without
# unmounting anything (sudo ./smb-wizard.sh --guard-all).
converter_todas_guardiao() {
  local f unit esc desc what where opts
  local bak
  bak="/etc/smb-wizard/backup/$(date +%Y-%m-%d-%H%M%S)"
  coletar_montagens
  if (( ${#UNIT_FILES[@]} == 0 )); then
    msg migrate_none; echo
    return 0
  fi
  msg migrate_title; echo
  for f in "${UNIT_FILES[@]}"; do
    unit="$(basename "$f")"
    esc="${unit%.mount}"
    if [[ "$(unit_boot_mode "$f")" == 4 || "$(unit_boot_mode "$f")" == 5 ]]; then
      echo "$(msg migrate_skip) $unit"
      continue
    fi
    desc="$(grep -m1 '^Description=' "$f" | cut -d= -f2-)"
    what="$(grep -m1 '^What=' "$f" | cut -d= -f2-)"
    where="$(grep -m1 '^Where=' "$f" | cut -d= -f2-)"
    opts="$(grep -m1 '^Options=' "$f" | cut -d= -f2-)"
    opts="$(sed -E 's/(^|,)nofail(,|$)/\1/; s/,$//; s/^,//' <<< "$opts")"
    # Cópia do que existia, para desfazer à mão se preciso.
    # Copy of what was there, to undo by hand if needed.
    sudo mkdir -p "$bak"
    sudo cp -p "$f" "$bak"/
    [[ -f "$UNIT_DIR/$(wait_unit_name "$esc")" ]] && sudo cp -p "$UNIT_DIR/$(wait_unit_name "$esc")" "$bak"/
    if [[ -n "$(unit_wait_unit "$f")" ]]; then
      remover_unidade_espera "$esc" > /dev/null || true
    fi
    gerar_unidade "$f" "$desc" "$what" "$where" "$opts" 4 30 ""
    validar_unidade "$f" > /dev/null || { msg unit_error; echo; return 1; }
    sudo systemctl daemon-reload
    sudo systemctl disable "$unit" &>/dev/null || true
    sudo systemctl enable "$unit" &>/dev/null || true
    echo "$(msg migrate_unit) $unit"
  done
  sudo systemctl daemon-reload
  instalar_guardiao
  echo
  [[ -d "$bak" ]] && echo "    backup: $bak"
  msg migrate_done; echo
}

# aplicar_dono_todas <usuario|"todos">: grava as permissões em todas as
# montagens SMB; valem na próxima montagem (use --remount para já).
aplicar_dono_todas() {
  local u="$1" f opts
  [[ "$u" == "todos" || "$u" == "all" ]] && u=""
  if [[ -n "$u" ]] && ! id -u "$u" &>/dev/null; then
    echo "$(msg owner_unknown) $u"; return 1
  fi
  coletar_montagens
  for f in ${UNIT_FILES[@]+"${UNIT_FILES[@]}"}; do
    opts="$(grep -m1 '^Options=' "$f" | cut -d= -f2-)"
    opts="$(trocar_permissao "$opts" "$u")"
    gravar_opcoes "$f" "$opts"
    echo "$(msg owner_set) $(basename "$f"): $(descrever_permissao "$opts")"
  done
  sudo systemctl daemon-reload
}

# ╔══════════════════════════════════════════════════════════════╗
# ║  PASTAS DA VERSÃO 1 / VERSION 1 FOLDERS                      ║
# ╚══════════════════════════════════════════════════════════════╝
#
# A v1 gerava montagens que seguram o boot (modos 1 a 3), abertas a todo
# usuário (noperm), com serviço de espera, versão do SMB fixa (vers=3.0 era o
# padrão) e quase sempre pelo IP. Cada um desses sinais vira uma frase; a
# atualização testa antes de trocar o endereço ou a versão e guarda cópia.
# v1 made mounts that hold up boot (modes 1 to 3), open to every user (noperm),
# with a wait service, a fixed SMB version (vers=3.0 was the default) and almost
# always by IP. Each sign becomes a sentence; the upgrade tests before changing
# the address or the version, and keeps a backup.

declare -A NOME_CACHE=()

# nome_de_ip <ip> -> NOME_IP, um nome que resolve para esse mesmo IP (ex.:
# piano.local). Grava em variável, não imprime: chamada por substituição de
# comando, o cache ficaria preso no subshell e cada tela repetiria as consultas.
# Sets NOME_IP instead of printing: through command substitution the cache would
# be trapped in the subshell and every screen would repeat the lookups.
nome_de_ip() {
  local ip="$1" n="" nb=""
  NOME_IP=""
  if [[ -n "${NOME_CACHE[$ip]+x}" ]]; then
    NOME_IP="${NOME_CACHE[$ip]}"
    [[ -n "$NOME_IP" ]]
    return
  fi
  n="$(timeout 2 getent hosts "$ip" 2>/dev/null | awk '{print $2; exit}' || true)"
  if [[ -z "$n" ]]; then
    coletar_mdns
    n="$(awk -F';' -v ip="$ip" '$3 == "IPv4" && $8 == ip {print $7; exit}' <<< "$MDNS_CACHE" || true)"
  fi
  if [[ -z "$n" ]] && command -v nmblookup &>/dev/null; then
    nb="$(timeout 3 nmblookup -A "$ip" 2>/dev/null | awk '$2 == "<00>" && $0 !~ /GROUP/ {print $1; exit}' || true)"
    [[ -n "$nb" ]] && n="$nb.local"
  fi
  n="${n,,}"
  if [[ -n "$n" && "$(timeout 3 getent hosts "$n" 2>/dev/null | awk '{print $1; exit}' || true)" == "$ip" ]]; then
    NOME_CACHE[$ip]="$n"; NOME_IP="$n"; return 0
  fi
  NOME_CACHE[$ip]=""
  return 1
}

# sinais_antiga <unit_file> -> ANT_SINAIS (frases) e ANT_NOME (nome no lugar do IP)
# Devolve 0 se a pasta tem algum sinal da v1.
sinais_antiga() {
  local f="$1" opts what srv vers modo feita
  ANT_SINAIS=(); ANT_NOME=""
  # Marcada pela v2 em diante: escolhas do Avançado (modo de espera, versão
  # fixa, IP) são de propósito e não contam como sinal de versão antiga.
  # Marked by v2 onwards: Advanced choices (wait mode, fixed version, IP) are
  # deliberate and do not count as signs of an old version.
  feita="$(versao_unidade "$f")"
  [[ "$feita" =~ ^([0-9]+) ]] && (( BASH_REMATCH[1] >= 2 )) && return 1
  opts="$(grep -m1 '^Options=' "$f" | cut -d= -f2-)"
  what="$(grep -m1 '^What=' "$f" | cut -d= -f2-)"
  srv="$(servidor_de "$what")"
  modo="$(unit_boot_mode "$f")"
  (( modo < 4 )) && ANT_SINAIS+=("$(t 'pode segurar o boot e não volta sozinha se o NAS reiniciar' 'can hold up boot and does not come back by itself if the NAS reboots')")
  [[ ",$opts," == *,noperm,* ]] && ANT_SINAIS+=("$(t 'qualquer usuário ou programa deste computador abre os arquivos' 'any user or program on this computer can open the files')")
  [[ -n "$(unit_wait_unit "$f")" ]] && ANT_SINAIS+=("$(t 'tem um serviço de espera que não é mais preciso' 'has a wait service that is no longer needed')")
  vers="$(grep -oE '(^|,)vers=[^,]+' <<< "$opts" | cut -d= -f2 || true)"
  [[ -n "$vers" && "$vers" != default ]] && ANT_SINAIS+=("$(t "usa a versão $vers do SMB fixa, em vez da melhor que o NAS aceitar" "uses SMB version $vers fixed, instead of the best the NAS accepts")")
  if e_ipv4 "$srv" && nome_de_ip "$srv"; then
    ANT_NOME="$NOME_IP"
    ANT_SINAIS+=("$(t "usa o endereço $srv, que muda se o roteador der outro; o nome $ANT_NOME funciona" "uses the address $srv, which changes if the router hands out another; the name $ANT_NOME works")")
  else
    ANT_NOME=""
  fi
  (( ${#ANT_SINAIS[@]} > 0 ))
}

# contar_antigas -> ANTIGAS (índices em UNIT_FILES); chama coletar_montagens antes
contar_antigas() {
  local i
  ANTIGAS=()
  for i in "${!UNIT_FILES[@]}"; do
    sinais_antiga "${UNIT_FILES[$i]}" && ANTIGAS+=("$i")
  done
  return 0
}

# testar_montagem <what> <options>: monta numa pasta temporária e desmonta
testar_montagem() {
  local what="$1" opts="$2" dir rc=1
  dir="$(sudo mktemp -d /run/smb-wizard-teste-XXXXXX)" || return 1
  sudo timeout 25 mount -t cifs "$what" "$dir" -o "$opts" &>/dev/null && rc=0
  if (( rc == 0 )); then sudo umount "$dir" 2>/dev/null || sudo umount -l "$dir" 2>/dev/null || true; fi
  sudo rmdir "$dir" 2>/dev/null || true
  return "$rc"
}

assistente_atualizar() {
  coletar_montagens
  contar_antigas
  echo
  if (( ${#ANTIGAS[@]} == 0 )); then
    linha_ok "$(t 'Nenhuma pasta antiga: todas já estão no jeito atual.' 'No old folders: all of them are already up to date.')"
    return
  fi
  say "Estas pastas foram criadas por uma versão antiga do smb-wizard:" \
      "These folders were made by an old version of smb-wizard:"
  local i s
  for i in "${ANTIGAS[@]}"; do
    sinais_antiga "${UNIT_FILES[$i]}"
    echo
    echo "  $C_B$(rotulo_pasta "$i")$C_0"
    for s in "${ANT_SINAIS[@]}"; do echo "      - $s"; done
  done
  echo
  say "Quais atualizar?" "Which ones should be updated?"
  msg deps_hint; echo
  local labels=()
  for i in "${ANTIGAS[@]}"; do labels+=("$(rotulo_pasta "$i")"); done
  MULTISELECT_PRESELECTED="*"
  menu_multiselect "${labels[@]}"
  MULTISELECT_PRESELECTED=""
  local escolhidas=() k
  for k in ${SELECTED_INDEXES[@]+"${SELECTED_INDEXES[@]}"}; do escolhidas+=("${ANTIGAS[$((k - 1))]}"); done
  (( ${#escolhidas[@]} > 0 )) || { say "Nada escolhido." "Nothing chosen."; return; }

  local modo=4
  echo
  say "Este computador fica sempre na rede do NAS?" "Does this computer always stay on the NAS's network?"
  menu_select "$(t 'Sim, fica sempre aqui (computador de mesa, servidor, Raspberry Pi)' 'Yes, it always stays here (desktop, server, Raspberry Pi)')" \
              "$(t 'Não, ele sai de casa (notebook, Steam Deck): conectar só quando eu abrir a pasta' 'No, it leaves home (laptop, Steam Deck): connect only when I open the folder')"
  (( SELECTED_INDEX == 2 )) && modo=5

  local precisa_dono=0
  for i in "${escolhidas[@]}"; do
    [[ ",$(grep -m1 '^Options=' "${UNIT_FILES[$i]}" | cut -d= -f2-)," == *,noperm,* ]] && precisa_dono=1
  done
  (( precisa_dono == 1 )) && perguntar_dono

  secao "$(t 'Resumo' 'Summary')"
  say "Vou fazer assim, em cada pasta escolhida:" "Here is the plan, for each chosen folder:"
  if (( modo == 5 )); then
    say "  - Conectar só quando a pasta for aberta (sob demanda)." "  - Connect only when the folder is opened (on demand)."
  else
    say "  - Modo guardião: o boot não espera, e a pasta volta sozinha quando o NAS voltar." "  - Guard mode: boot does not wait, and the folder comes back by itself when the NAS does."
  fi
  (( precisa_dono == 1 )) && say "  - Neste computador, só ${MOUNT_OWNER:-$(t 'todos' 'everyone')} abre os arquivos." "  - On this computer, only ${MOUNT_OWNER:-everyone} may open the files."
  say "  - Trocar o IP pelo nome e a versão fixa do SMB pela negociada, só se o teste montar; se não montar, fica como está." \
      "  - Swap the IP for the name and the fixed SMB version for the negotiated one, only if the test mounts; otherwise it stays as is."
  say "  - Guardar cópia das unidades em /etc/smb-wizard/backup e remontar. Os programas que dependem delas (ex.: Docker) param por alguns segundos e voltam sozinhos." \
      "  - Keep a copy of the units in /etc/smb-wizard/backup and remount. Programs that depend on them (e.g. Docker) stop for a few seconds and come back by themselves."
  echo
  sim_nao "Atualizar?" "Update?" s || { say "Cancelado." "Cancelled."; return; }

  local LOG bak f unit esc what where opts desc srv share novo_what novas base vers mudou remontar=() feitas=()
  LOG="$(mktemp /tmp/smb-wizard-XXXXXX.log)"
  bak="/etc/smb-wizard/backup/$(date +%Y-%m-%d-%H%M%S)"
  sudo mkdir -p "$bak"
  secao "$(t 'Atualizando' 'Updating')"
  for i in "${escolhidas[@]}"; do
    f="${UNIT_FILES[$i]}"; unit="$(basename "$f")"; esc="${unit%.mount}"
    printf '  %s%s ...%s' "$C_D" "${WHERES[$i]}" "$C_0"
    sinais_antiga "$f"
    desc="$(grep -m1 '^Description=' "$f" | cut -d= -f2-)"
    what="$(grep -m1 '^What=' "$f" | cut -d= -f2-)"
    where="$(grep -m1 '^Where=' "$f" | cut -d= -f2-)"
    opts="$(grep -m1 '^Options=' "$f" | cut -d= -f2-)"
    opts="$(sed -E 's/(^|,)nofail(,|$)/\1/; s/,$//; s/^,//' <<< "$opts")"
    srv="$(servidor_de "$what")"; share="$(share_de "$what")"
    novo_what="$what"; novas="$opts"; mudou=()
    # O teste usa as opções sem as de dono: o mount de teste é do root.
    # The test uses the options without the owner ones: the test mount is root's.
    base="$(trocar_permissao "$opts" "" | sed -E 's/(^|,)(file_mode|dir_mode)=[0-9]+//g; s/(^|,)noperm//g; s/^,//')"
    if [[ -n "$ANT_NOME" ]] && testar_montagem "//$ANT_NOME/$share" "$base" ; then
      novo_what="//$ANT_NOME/$share"; mudou+=("$(t "nome $ANT_NOME" "name $ANT_NOME")")
    fi
    vers="$(grep -oE '(^|,)vers=[^,]+' <<< "$opts" | cut -d= -f2 || true)"
    if [[ -n "$vers" && "$vers" != default ]]; then
      local base2; base2="$(sed -E "s/(^|,)vers=[^,]+/\1vers=default/" <<< "$base")"
      if testar_montagem "$novo_what" "$base2"; then
        novas="$(sed -E "s/(^|,)vers=[^,]+/\1vers=default/" <<< "$novas")"; mudou+=("$(t 'SMB negociado' 'negotiated SMB')")
      fi
    fi
    if [[ ",$opts," == *,noperm,* ]]; then
      novas="$(trocar_permissao "$novas" "$MOUNT_OWNER")"; mudou+=("$(t "dono ${MOUNT_OWNER:-todos}" "owner ${MOUNT_OWNER:-all}")")
    fi
    {
      sudo cp -p "$f" "$bak"/
      [[ -f "$UNIT_DIR/$(wait_unit_name "$esc")" ]] && sudo cp -p "$UNIT_DIR/$(wait_unit_name "$esc")" "$bak"/
      [[ -n "$(unit_wait_unit "$f")" ]] && remover_unidade_espera "$esc"
      (( modo == 5 )) && remover_dependencias "$esc"
      gerar_unidade "$f" "$desc" "$novo_what" "$where" "$novas" "$modo" 30 ""
    } >> "$LOG" 2>&1
    if ! validar_unidade "$f" >> "$LOG" 2>&1; then
      # Unidade inválida: volta a cópia.
      # Invalid unit: put the copy back.
      sudo cp -p "$bak/$unit" "$f"
      printf '\r'; tput el 2>/dev/null || true
      linha_erro "$(t "${WHERES[$i]}: não deu para atualizar; ficou como estava." "${WHERES[$i]}: could not be updated; left as it was.")"
      continue
    fi
    (( modo == 5 )) && mudou=("$(t 'sob demanda' 'on demand')" ${mudou[@]+"${mudou[@]}"}) || mudou=("$(t 'guardião' 'guard')" ${mudou[@]+"${mudou[@]}"})
    printf '\r'; tput el 2>/dev/null || true
    linha_ok "${WHERES[$i]}: $(IFS=,; echo "${mudou[*]}" | sed 's/,/, /g')"
    anotar "$(linha_ok "$(t "Atualizada: ${WHERES[$i]}" "Updated: ${WHERES[$i]}") ($(IFS=,; echo "${mudou[*]}" | sed 's/,/, /g'))")"
    remontar+=("$f"); feitas+=("$f")
  done
  sudo systemctl daemon-reload
  if (( ${#remontar[@]} > 0 )); then
    {
      for f in "${remontar[@]}"; do
        sudo systemctl disable "$(basename "$f")" &>/dev/null || true
        if (( modo == 5 )); then ligar_unidade "$f" || true; else sudo systemctl enable "$(basename "$f")" || true; fi
      done
      if (( modo == 4 )); then
        instalar_guardiao
        remontar_montagens "${remontar[@]}"
      else
        remover_guardiao_se_ocioso
      fi
    } >> "$LOG" 2>&1
  fi
  echo
  linha_ok "$C_B$(t "Pronto! ${#feitas[@]} pasta(s) atualizada(s)." "Done! ${#feitas[@]} folder(s) updated.")$C_0"
  say "  Cópia das unidades antigas: $bak" "  Copy of the old units: $bak"
  como_conferir ${feitas[@]+"${feitas[@]}"}
  echo
  say "Detalhes técnicos: $LOG" "Technical details: $LOG"
  anotar "    $(t 'Cópia das unidades antigas' 'Copy of the old units'): $bak"
  anotar "    $(t 'Registro' 'Log'): $LOG"
}

# ╔══════════════════════════════════════════════════════════════╗
# ║  ASSISTENTE / WIZARD                                         ║
# ╚══════════════════════════════════════════════════════════════╝
#
# O caminho principal só pergunta o que uma pessoa leiga sabe responder (qual
# NAS, usuário e senha, quais pastas, quem pode abrir, se o Docker usa) e
# decide o resto pelo recomendado: modo guardião, versão SMB negociada, pasta
# em $MOUNT_BASE. Tudo o que é técnico fica no menu Avançado.
# The main path only asks what a non-technical person can answer (which NAS,
# user and password, which folders, who may open them, whether Docker uses
# them) and settles the rest on the recommended choice: guard mode, negotiated
# SMB version, folder under $MOUNT_BASE. Everything technical lives under
# Advanced.

# t <pt> <en> -> texto no idioma da interface, sem quebra de linha
t() { if [[ "$LANG_CODE" == "pt" ]]; then printf '%s' "$1"; else printf '%s' "$2"; fi; }
# say <pt> <en> -> uma linha
say() { t "$1" "$2"; echo; }

# sim_nao <pt> <en> [s|n] -> 0 = sim
sim_nao() {
  local padrao="${3:-n}" r="" dica
  if [[ "$padrao" == "s" ]]; then dica="$(t '[S/n]' '[Y/n]')"; else dica="$(t '[s/N]' '[y/N]')"; fi
  read -rp "$(t "$1" "$2") $dica " r || true
  r="${r:-$padrao}"
  [[ "$r" =~ ^[sSyY] ]]
}

servidor_de() { local w="${1#//}"; echo "${w%%/*}"; }
share_de()    { local w="${1#//}"; echo "${w#*/}"; }

# porta_aberta <host> <porta> [segundos]
porta_aberta() { timeout "${3:-2}" bash -c "exec 3<>/dev/tcp/$1/$2" 2>/dev/null; }

# sondar_porta <ip> <porta> <segundos> -> aberta | recusada | silencio
# Recusada na hora = nada escuta ali; silêncio = filtrado, bloqueado ou desligado.
# Refused at once = nothing listens there; silence = filtered, blocked or off.
sondar_porta() {
  local out rc=0
  out="$(LC_ALL=C timeout "$3" bash -c "exec 3<>/dev/tcp/$1/$2" 2>&1)" || rc=$?
  if (( rc == 0 )); then echo aberta
  elif [[ "$out" == *refused* ]]; then echo recusada
  else echo silencio
  fi
}

# ── Estado das pastas / folder state ─────────────────────────────────────────

# estado_pasta <unit_file> <where> <what> -> ESTADO, ESTADO_TXT
estado_pasta() {
  local f="$1" where="$2" what="$3" unit srv
  unit="$(basename "$f")"
  srv="$(servidor_de "$what")"
  if findmnt -rn -t cifs --mountpoint "$where" &>/dev/null; then
    if timeout -s KILL 3 stat -f -- "$where" &>/dev/null; then ESTADO=ok; else ESTADO=travada; fi
  elif (( $(unit_boot_mode "$f") == 5 )); then
    if systemctl is-active -q "$(basename "$(automount_de "$f")")"; then ESTADO=demanda; else ESTADO=desligada; fi
  elif ! systemctl is-enabled -q "$unit" 2>/dev/null; then
    ESTADO=desligada
  elif porta_aberta "$srv" 445 2; then
    ESTADO=falhou
  else
    ESTADO=esperando
  fi
  case "$ESTADO" in
    ok)        ESTADO_TXT="$(t 'conectada' 'connected')" ;;
    demanda)   ESTADO_TXT="$(t 'pronta: conecta quando a pasta for aberta' 'ready: connects when the folder is opened')" ;;
    travada)   ESTADO_TXT="$(t 'não responde (o NAS pode ter reiniciado)' 'not responding (the NAS may have rebooted)')" ;;
    desligada) ESTADO_TXT="$(t 'desligada' 'turned off')" ;;
    falhou)    ESTADO_TXT="$(t 'não conectou, mas o NAS está no ar' 'not connected, but the NAS is up')" ;;
    esperando) ESTADO_TXT="$(t 'esperando o NAS ligar' 'waiting for the NAS')" ;;
  esac
}

# estado_colorido -> ESTADO_TXT com símbolo e cor
estado_colorido() {
  case "$ESTADO" in
    ok|demanda) printf '%s%s %s%s' "$C_VERDE" "$S_OK" "$ESTADO_TXT" "$C_0" ;;
    esperando)  printf '%s%s %s%s' "$C_AMAR" "$S_AVISO" "$ESTADO_TXT" "$C_0" ;;
    *)          printf '%s%s %s%s' "$C_VERM" "$S_ERRO" "$ESTADO_TXT" "$C_0" ;;
  esac
}

# quem_abre <options> -> frase curta
quem_abre() {
  local opts="$1" uid
  if [[ ",$opts," == *,noperm,* ]]; then
    t 'todos os usuários e programas' 'every user and program'
    return
  fi
  uid="$(grep -oE '(^|,)uid=[0-9]+' <<< "$opts" | grep -oE '[0-9]+' || true)"
  if [[ -n "$uid" ]]; then
    printf '%s %s' "$(t 'só' 'only')" "$(id -nu "$uid" 2>/dev/null || echo "uid $uid")"
  else
    t 'só o administrador (root)' 'only the administrator (root)'
  fi
}

# rotulo_pasta <i> -> "Fotos (nas) em /mnt/fotos"
rotulo_pasta() {
  local i="$1"
  printf '%s (%s) %s %s' "$(share_de "${WHATS[$i]}")" "$(servidor_de "${WHATS[$i]}")" \
    "$(t 'em' 'at')" "${WHERES[$i]}"
}

# linha_estado -> "3 pastas conectadas, 1 esperando o NAS"
linha_estado() {
  coletar_montagens
  local n=${#UNIT_FILES[@]} i ok=0 esp=0 prob=0
  ANTIGAS=()
  if (( n == 0 )); then
    say "Nenhuma pasta da rede conectada ainda." "No network folder connected yet."
    return
  fi
  for i in "${!UNIT_FILES[@]}"; do
    estado_pasta "${UNIT_FILES[$i]}" "${WHERES[$i]}" "${WHATS[$i]}"
    case "$ESTADO" in
      ok|demanda) ok=$((ok + 1)) ;;
      esperando) esp=$((esp + 1)) ;;
      *) prob=$((prob + 1)) ;;
    esac
  done
  local partes=()
  (( ok > 0 ))   && partes+=("$C_VERDE$S_OK $ok $(t 'em ordem' 'fine')$C_0")
  (( esp > 0 ))  && partes+=("$C_AMAR$S_AVISO $esp $(t 'esperando o NAS' 'waiting for the NAS')$C_0")
  (( prob > 0 )) && partes+=("$C_VERM$S_ERRO $prob $(t 'com problema' 'with a problem')$C_0")
  local junto="" pt
  for pt in "${partes[@]}"; do junto="${junto:+$junto, }$pt"; done
  printf '%s %s\n' "$(t 'Pastas da rede:' 'Network folders:')" "$junto"
  (( prob > 0 )) && say "  Use \"Verificar e consertar\"." "  Use \"Check and fix\"."
  contar_antigas
  if (( ${#ANTIGAS[@]} > 0 )); then
    linha_aviso "$(t "${#ANTIGAS[@]} pasta(s) criada(s) por uma versão antiga do smb-wizard. Use \"Atualizar as pastas antigas\"." \
                     "${#ANTIGAS[@]} folder(s) made by an old version of smb-wizard. Use \"Update old folders\".")"
  fi
  return 0
}

# campo <rótulo> <valor>: alinha pelo número de caracteres, não de bytes
# (o printf %-Ns conta bytes, e "situação" tem dois caracteres de 2 bytes).
# campo <label> <value>: aligns by characters, not bytes (printf %-Ns counts
# bytes, and accented labels have multi-byte characters).
# Conta os caracteres tirando os bytes de continuação do UTF-8, para dar certo
# mesmo quando o locale pedido (pt_BR.UTF-8) não está instalado e o bash conta bytes.
# Counts characters by dropping UTF-8 continuation bytes, so it works even when
# the requested locale is not installed and bash counts bytes.
campo() {
  local n
  n="$(printf '%s' "$1" | LC_ALL=C tr -d '\200-\277' | LC_ALL=C wc -c)"
  printf '      %s%*s %s\n' "$1" $(( 23 - n > 0 ? 23 - n : 0 )) '' "$2"
}

ver_pastas() {
  coletar_montagens
  echo
  if (( ${#UNIT_FILES[@]} == 0 )); then
    say "Nenhuma pasta da rede conectada ainda." "No network folder connected yet."
    return
  fi
  local i opts deps
  for i in "${!UNIT_FILES[@]}"; do
    estado_pasta "${UNIT_FILES[$i]}" "${WHERES[$i]}" "${WHATS[$i]}"
    opts="$(grep -m1 '^Options=' "${UNIT_FILES[$i]}" | cut -d= -f2-)"
    deps="$(listar_dependencias "$(basename "${UNIT_FILES[$i]}" .mount)")"
    echo "  $C_B$(share_de "${WHATS[$i]}")$C_0, $(t 'do' 'from') $(servidor_de "${WHATS[$i]}")"
    campo "$(t 'aparece em:' 'shows up at:')" "${WHERES[$i]}"
    campo "$(t 'situação:' 'status:')" "$(estado_colorido)"
    campo "$(t 'quem pode abrir:' 'who may open it:')" "$(quem_abre "$opts")"
    [[ -n "$deps" ]] && campo "$(t 'programas que esperam:' 'programs that wait:')" "$deps"
    if (( $(unit_boot_mode "${UNIT_FILES[$i]}") == 5 )); then
      campo "$(t 'quando conecta:' 'when it connects:')" "$(t 'só quando a pasta é aberta' 'only when the folder is opened')"
    elif (( $(unit_boot_mode "${UNIT_FILES[$i]}") != 4 )); then
      echo "      $(t 'aviso: conectada do jeito antigo, que pode segurar o boot' 'note: connected the old way, which can hold up boot')"
    fi
    echo
  done
}

# escolher_pasta <titulo pt> <titulo en> -> PASTA_IDX (-1 = voltar)
escolher_pasta() {
  coletar_montagens
  PASTA_IDX=-1
  echo
  if (( ${#UNIT_FILES[@]} == 0 )); then
    say "Nenhuma pasta da rede conectada ainda." "No network folder connected yet."
    return
  fi
  say "$1" "$2"
  local labels=() i
  for i in "${!UNIT_FILES[@]}"; do labels+=("$(rotulo_pasta "$i")"); done
  labels+=("$(t 'Voltar' 'Back')")
  menu_select "${labels[@]}"
  (( SELECTED_INDEX >= 1 && SELECTED_INDEX <= ${#UNIT_FILES[@]} )) && PASTA_IDX=$((SELECTED_INDEX - 1))
  return 0
}

# ── Marcas / brands ──────────────────────────────────────────────────────────
#
# Descobre a marca pelo que o aparelho anuncia (mDNS), pela página do painel e
# pelo fabricante da placa de rede. As instruções ficam em marca_info.
# Finds the brand from what the device announces (mDNS), from its admin page
# and from the network card's maker. The instructions live in marca_info.

MARCAS=(synology qnap wd truenas unraid omv asustor terramaster ugreen buffalo netgear asus tplink fritzbox windows mac)
PORTAS_PAINEL=(80 443 5000 5001 8000 8001 8080 8181 5443 9999 9443)
MDNS_CACHE=""
MDNS_LIDO=0

coletar_mdns() {
  (( MDNS_LIDO == 1 )) && return 0
  MDNS_LIDO=1
  command -v avahi-browse &>/dev/null || return 0
  # -k: tipos de serviço crus (_smb._tcp), sem tradução para nomes legíveis.
  # -k: raw service types (_smb._tcp), not translated into readable names.
  MDNS_CACHE="$(timeout 6 avahi-browse -aprtk 2>/dev/null | grep -a '^=' || true)"
}

# mdns_texto <texto com \DDD> -> texto (o avahi escapa bytes em decimal)
# mdns_texto <text with \DDD> -> text (avahi escapes bytes in decimal)
mdns_texto() {
  local s="$1" o=""
  while [[ "$s" =~ ^([^\\]*)\\([0-9]{3})(.*)$ ]]; do
    o="$o${BASH_REMATCH[1]}$(printf "\\$(printf '%03o' "$((10#${BASH_REMATCH[2]}))")")"
    s="${BASH_REMATCH[3]}"
  done
  printf '%s' "$o$s"
}

# marca_por_texto <texto> -> chave da marca ou vazio
marca_por_texto() {
  local s="${1,,}"
  case "$s" in
    *synology*|*diskstation*|*rackstation*)        echo synology ;;
    *qnap*|*"qts "*|*quts*)                         echo qnap ;;
    *"my cloud"*|*mycloud*|*"western digital"*) echo wd ;;
    *truenas*|*freenas*|*ixsystems*)                echo truenas ;;
    *unraid*)                                       echo unraid ;;
    *openmediavault*)                               echo omv ;;
    *asustor*)                                      echo asustor ;;
    *terramaster*)                                  echo terramaster ;;
    *ugreen*|*ugos*)                                echo ugreen ;;
    *buffalo*|*terastation*|*linkstation*)          echo buffalo ;;
    *readynas*)                                     echo netgear ;;
    *fritz*)                                        echo fritzbox ;;
    *asuswrt*|*"asus router"*|*rt-ax*|*rt-ac*|*gt-ax*|*zenwifi*) echo asus ;;
    *tp-link*|*tplink*|*archer*|*deco*)             echo tplink ;;
    *)
      # NAS com Samba se anunciam com modelos de Mac de servidor (Xserve,
      # MacPro7,1, MacSamba); só os modelos de Mac de pessoa contam.
      # Samba-based NAS devices announce server Mac models (Xserve, MacPro7,1,
      # MacSamba); only personal Mac models count.
      if [[ "$s" =~ model=(macbook|imac|macmini|mac[0-9]+,) ]]; then echo mac; else echo ""; fi ;;
  esac
}

# marca_por_mac <mac> -> chave ou vazio (só prefixos conferidos)
marca_por_mac() {
  local m="${1,,}"
  case "${m:0:8}" in
    00:11:32)          echo synology ;;
    00:08:9b|24:5e:be) echo qnap ;;
    00:90:a9)          echo wd ;;
    *)                 echo "" ;;
  esac
}

mac_de() { ip -4 neigh show "$1" 2>/dev/null | awk '/lladdr/ {print $3; exit}'; }

# identificar_marca <ip> [portas abertas] [sondado] -> MARCA
# Com "sondado", a lista de portas abertas já é a verdade e nada é sondado de novo.
# With "sondado", the open-port list is final and nothing is probed again.
identificar_marca() {
  local ip="$1" abertas="${2:-}" sondado="${3:-}" p txt=""
  MARCA=""
  coletar_mdns
  if [[ -n "$MDNS_CACHE" ]]; then
    MARCA="$(marca_por_texto "$(grep -F ";$ip;" <<< "$MDNS_CACHE" | tr '\n' ' ')")"
    [[ -n "$MARCA" ]] && return 0
  fi
  MARCA="$(marca_por_mac "$(mac_de "$ip")")"
  [[ -n "$MARCA" ]] && return 0
  if command -v curl &>/dev/null; then
    # Assinaturas mais firmes primeiro: a API pública do DSM e o authLogin do QNAP.
    # Firmer signatures first: DSM's public API and QNAP's authLogin.
    for p in 5000 5001 80 443 8080; do
      if [[ -n "$abertas" || -n "$sondado" ]]; then
        [[ " $abertas " == *" $p "* ]] || continue
      else
        porta_aberta "$ip" "$p" 1 || continue
      fi
      local esq=http; case "$p" in 443|5001) esq=https ;; esac
      txt="$(curl -sk -m 3 "$esq://$ip:$p/webapi/query.cgi?api=SYNO.API.Info&version=1&method=query&query=SYNO.API.Auth" 2>/dev/null | head -c 2000 || true)"
      [[ "$txt" == *'"success":true'* && "$txt" == *SYNO.API.Auth* ]] && { MARCA=synology; return 0; }
      txt="$(curl -sk -m 3 "$esq://$ip:$p/cgi-bin/authLogin.cgi" 2>/dev/null | head -c 4000 || true)"
      [[ "$txt" == *QDocRoot* ]] && { MARCA=qnap; return 0; }
    done
    for p in "${PORTAS_PAINEL[@]}"; do
      if [[ -n "$abertas" || -n "$sondado" ]]; then
        [[ " $abertas " == *" $p "* ]] || continue
      else
        porta_aberta "$ip" "$p" 1 || continue
      fi
      case "$p" in 443|5001|8001|5443|9443) txt="$(curl -sk -m 3 -D - "https://$ip:$p/" 2>/dev/null | head -c 30000 || true)" ;;
        *) txt="$(curl -s -m 3 -L --max-redirs 2 -D - "http://$ip:$p/" 2>/dev/null | head -c 30000 || true)" ;;
      esac
      MARCA="$(marca_por_texto "$txt")"
      [[ -n "$MARCA" ]] && return 0
    done
  fi
  # Porta 135 (RPC) com 139/445 é a cara de um Windows.
  # Port 135 (RPC) alongside 139/445 is what a Windows PC looks like.
  if [[ " $abertas " == *" 135 "* ]]; then MARCA=windows; fi
  return 0
}

# marca_info <marca> <nome|tipo|smb|bloqueio|achar> -> texto no idioma da interface
# Tabela única: quando um fabricante mudar um menu, é só aqui. Caminhos
# conferidos na documentação oficial de cada fabricante em 12/12/2026; onde o
# painel não tem português, os nomes ficam como aparecem nele.
# Single table: when a vendor moves a menu, this is the only place to touch.
# Paths checked against each vendor's official documentation on 2026-12-12;
# where the admin page has no Portuguese, labels stay as they appear in it.
marca_info() {
  local m="$1" c="$2"
  case "$m:$c" in
    synology:nome) echo "Synology" ;;
    synology:tipo) echo nas ;;
    synology:smb)  t "Painel de controle > Serviços de arquivos > SMB > Habilitar serviço SMB" \
                     "Control Panel > File Services > SMB > Enable SMB service" ;;
    synology:bloqueio) t "Painel de controle > Segurança > Proteção > Bloqueio Automático > Lista de bloqueio/permissão, e Painel de controle > Segurança > Firewall. Na rede local o Synology só bloqueia por essa lista ou pelo firewall." \
                         "Control Panel > Security > Protection > Auto Block > Allow/Block List, and Control Panel > Security > Firewall. On the local network a Synology only blocks through that list or the firewall." ;;
    synology:achar) t "Synology Assistant (programa para computador) ou find.synology.com" \
                      "Synology Assistant (desktop app) or find.synology.com" ;;

    qnap:nome) echo "QNAP" ;;
    qnap:tipo) echo nas ;;
    qnap:smb)  t "Control Panel > Network & File Services > Win/Mac/NFS/WebDAV > Microsoft Networking > \"Enable file service for Microsoft networking\"" \
                 "Control Panel > Network & File Services > Win/Mac/NFS/WebDAV > Microsoft Networking > \"Enable file service for Microsoft networking\"" ;;
    qnap:bloqueio) t "Control Panel > System > Security: IP Access Protection (só vale para o SMB se ele estiver marcado) e Allow/Deny List. Com o QuFirewall instalado, o bloqueio fica nele." \
                     "Control Panel > System > Security: IP Access Protection (covers SMB only if ticked) and Allow/Deny List. With QuFirewall installed, blocking lives there." ;;
    qnap:achar) t "Qfinder Pro (programa para computador)" "Qfinder Pro (desktop app)" ;;

    wd:nome) echo "WD My Cloud" ;;
    wd:tipo) echo nas ;;
    wd:smb)  t "Configurações > Rede > Serviços do Windows > Protocolo SMB" \
               "Settings > Network > Windows Services > SMB Protocol" ;;
    wd:achar) t "Tente http://wdmycloud.local, ou a lista de aparelhos do roteador" \
                "Try http://wdmycloud.local, or the router's device list" ;;

    truenas:nome) echo "TrueNAS" ;;
    truenas:tipo) echo nas ;;
    truenas:smb)  t "System > Services > SMB: ligue e marque Start Automatically. A pasta precisa existir em Shares > Windows (SMB) Shares, e o usuário precisa da opção Samba Authentication ligada." \
                    "System > Services > SMB: turn it on and tick Start Automatically. The folder must exist under Shares > Windows (SMB) Shares, and the user needs Samba Authentication turned on." ;;
    truenas:bloqueio) t "O TrueNAS não tem bloqueio automático; confira Hosts Allow e Hosts Deny na pasta (Shares > Windows (SMB) Shares > Edit)." \
                        "TrueNAS has no auto block; check Hosts Allow and Hosts Deny on the share (Shares > Windows (SMB) Shares > Edit)." ;;
    truenas:achar) t "O endereço aparece na tela do console do próprio aparelho (\"The web user interface is at\"), ou tente truenas.local" \
                     "The address is on the device's own console screen (\"The web user interface is at\"), or try truenas.local" ;;

    unraid:nome) echo "Unraid" ;;
    unraid:tipo) echo nas ;;
    unraid:smb)  t "Settings > SMB > Enable SMB: Yes (com o array parado); em cada pasta, ligue SMB export." \
                   "Settings > SMB > Enable SMB: Yes (with the array stopped); on each share, turn SMB export on." ;;
    unraid:achar) t "Tente http://tower.local (nome padrão)" "Try http://tower.local (default name)" ;;

    omv:nome) echo "OpenMediaVault" ;;
    omv:tipo) echo nas ;;
    omv:smb)  t "Services > SMB/CIFS > Settings > Enabled (vem desligado); as pastas ficam em Services > SMB/CIFS > Shares." \
                "Services > SMB/CIFS > Settings > Enabled (off by default); shares live under Services > SMB/CIFS > Shares." ;;
    omv:bloqueio) t "O OpenMediaVault não tem bloqueio automático; confira Hosts allow e Hosts deny na pasta compartilhada." \
                    "OpenMediaVault has no auto block; check Hosts allow and Hosts deny on the share." ;;
    omv:achar) t "O endereço aparece na tela de login do console do próprio aparelho" \
                 "The address is shown on the device's own console login screen" ;;

    asustor:nome) echo "Asustor" ;;
    asustor:tipo) echo nas ;;
    asustor:smb)  t "Serviços > SMB" "Services > SMB" ;;
    asustor:bloqueio) t "ADM Defender > Proteção Inteligente > Lista negra automática (ADM 5); a lista confiável tem prioridade sobre ela." \
                        "ADM Defender > Intelligent Protection > Automatic Blacklist (ADM 5); the Trusted List takes priority over it." ;;
    asustor:achar) t "ASUSTOR Control Center (programa para computador)" "ASUSTOR Control Center (desktop app)" ;;

    terramaster:nome) echo "TerraMaster" ;;
    terramaster:tipo) echo nas ;;
    terramaster:smb)  t "Control Panel > SMB File Service (TOS 7: File Service > SMB)" \
                        "Control Panel > SMB File Service (TOS 7: File Service > SMB)" ;;
    terramaster:bloqueio) t "Control Panel > General Settings > Security > Accounts > Enable automatic blocking, e a Blocklist ao lado." \
                            "Control Panel > General Settings > Security > Accounts > Enable automatic blocking, and the Blocklist next to it." ;;
    terramaster:achar) t "Programa TNAS PC, ou a lista de aparelhos do roteador" "TNAS PC app, or the router's device list" ;;

    ugreen:nome) echo "UGREEN" ;;
    ugreen:tipo) echo nas ;;
    ugreen:smb)  t "Painel de controle > Serviço de arquivos > SMB > Ativar serviço SMB" \
                   "Control Panel > File Service > SMB > Enable SMB service" ;;
    ugreen:bloqueio) t "Painel de controle > Segurança > Bloqueio automático de IP; para liberar, Block management > Remover." \
                       "Control Panel > Security > IP Auto Block; to unblock, Block management > Remove." ;;
    ugreen:achar) t "App UGREEN NAS, ou a lista de aparelhos do roteador" "UGREEN NAS app, or the router's device list" ;;

    buffalo:nome) echo "Buffalo" ;;
    buffalo:tipo) echo nas ;;
    buffalo:smb)  t "Settings > File Sharing > ajustes ao lado de SMB > Edit; em cada pasta, LAN Protocol Support > SMB (Windows/Mac). Modelos antigos só falam SMB1: nesse caso use o menu Avançado." \
                    "Settings > File Sharing > settings next to SMB > Edit; on each folder, LAN Protocol Support > SMB (Windows/Mac). Older models only speak SMB1: then use the Advanced menu." ;;
    buffalo:achar) t "NAS Navigator2 (programa para computador)" "NAS Navigator2 (desktop app)" ;;

    netgear:nome) echo "Netgear ReadyNAS" ;;
    netgear:tipo) echo nas ;;
    netgear:smb)  t "System > Settings > Services > SMB" "System > Settings > Services > SMB" ;;
    netgear:achar) t "RAIDar (programa para computador) ou o visor do aparelho; o painel fica em https://<endereço>/admin" \
                     "RAIDar (desktop app) or the device's display; the admin page is https://<address>/admin" ;;

    asus:nome) echo "ASUS" ;;
    asus:tipo) echo router ;;
    asus:smb)  t "USB Application > Servers Center > Compartilhamento de local de rede (Samba) / Cloud Disk > Ativar compartilhamento. Modelos antigos podem falar só SMB1." \
                 "USB Application > Servers Center > Network Place (Samba) Share / Cloud Disk > Enable Share. Older models may only speak SMB1." ;;
    asus:achar) t "http://www.asusrouter.com ou o app ASUS Router" "http://www.asusrouter.com or the ASUS Router app" ;;

    tplink:nome) echo "TP-Link" ;;
    tplink:tipo) echo router ;;
    tplink:smb)  t "Avançado > USB > Dispositivo de Armazenamento USB > Método de acesso > Samba (o menu varia conforme o modelo). Muitos modelos antigos só falam SMB1." \
                   "Advanced > USB > USB Storage Device > Access Method > Samba for Windows (the menu varies by model). Many older models only speak SMB1." ;;
    tplink:achar) t "http://tplinkwifi.net ou o app Tether" "http://tplinkwifi.net or the Tether app" ;;

    fritzbox:nome) echo "FRITZ!Box" ;;
    fritzbox:tipo) echo router ;;
    fritzbox:smb)  t "Home Network > USB / Storage > Home Network Sharing > acesso como unidade de rede (SMB); o usuário do FRITZ!Box precisa da permissão Access to NAS contents." \
                     "Home Network > USB / Storage > Home Network Sharing > access as a network drive (SMB); the FRITZ!Box user needs the Access to NAS contents permission." ;;
    fritzbox:achar) t "http://fritz.box" "http://fritz.box" ;;

    windows:nome) echo "Windows" ;;
    windows:tipo) echo pc ;;
    windows:smb)  t "Em Configurações > Rede e Internet > Wi-Fi ou Ethernet, deixe o Tipo de perfil de rede em Rede privada; procure \"Gerenciar configurações avançadas de compartilhamento\" e ligue o compartilhamento de arquivos nas redes privadas. Para compartilhar a pasta: botão direito > Mostrar mais opções > Conceder acesso a > Pessoas específicas. Use um usuário com senha: o Windows 11 recusa visitante." \
                    "In Settings > Network & internet > Wi-Fi or Ethernet, set Network profile type to Private network; search for \"Manage advanced sharing settings\" and turn on file sharing for private networks. To share the folder: right-click > Show more options > Give access to > Specific people. Use a user with a password: Windows 11 refuses guests." ;;
    windows:bloqueio) t "No firewall do Windows, o grupo de regras Compartilhamento de Arquivos e Impressoras precisa estar liberado na rede privada." \
                        "In Windows Firewall, the File and Printer Sharing rule group must be allowed on the private network." ;;
    windows:achar) t "Configurações > Rede e Internet > Wi-Fi ou Ethernet > endereço IPv4" \
                     "Settings > Network & internet > Wi-Fi or Ethernet > IPv4 address" ;;

    mac:nome) echo "Mac" ;;
    mac:tipo) echo pc ;;
    mac:smb)  t "Ajustes do Sistema > Geral > Compartilhamento > botão (i) de Compartilhamento de Arquivos > Opções > Compartilhar arquivos e pastas usando SMB, e em Compartilhamento de Arquivos do Windows marque Ativo no seu usuário (pede a senha; sem isso o Mac recusa a conexão)." \
                "System Settings > General > Sharing > (i) next to File Sharing > Options > Share files and folders using SMB, and under Windows File Sharing turn On your user (it asks for the password; without it the Mac refuses the connection)." ;;
    mac:bloqueio) t "Ajustes do Sistema > Rede > Firewall > Opções: bloquear todas as conexões de entrada impede o compartilhamento." \
                    "System Settings > Network > Firewall > Options: blocking all incoming connections stops sharing." ;;
    mac:achar) t "Ajustes do Sistema > Geral > Compartilhamento > Compartilhamento de Arquivos mostra o endereço como smb://..." \
                 "System Settings > General > Sharing > File Sharing shows the address as smb://..." ;;
    *) echo "" ;;
  esac
}

# descrever_aparelho <marca> -> "um NAS Synology", "um computador Windows"...
descrever_aparelho() {
  local m="$1"
  case "$(marca_info "$m" tipo)" in
    nas)    printf '%s %s' "$(t 'um NAS' 'a')" "$(marca_info "$m" nome)$(t '' ' NAS')" ;;
    router) printf '%s %s' "$(t 'um roteador' 'a')" "$(marca_info "$m" nome)$(t '' ' router')" ;;
    pc)     printf '%s %s' "$(t 'um computador' 'a')" "$(marca_info "$m" nome)$(t '' ' computer')" ;;
    *)      t 'um aparelho' 'a device' ;;
  esac
}

# instrucoes_marca <marca> <smb|bloqueio|achar>
instrucoes_marca() {
  local m="$1" campo="$2" txt
  if [[ -z "$m" ]]; then
    case "$campo" in
      smb)      say "    No painel do aparelho, procure por SMB, \"Compartilhamento Windows\" ou CIFS e ligue." \
                    "    In the device's admin page, look for SMB, \"Windows file sharing\" or CIFS and turn it on." ;;
      bloqueio) say "    No painel do aparelho, procure por bloqueio automático, lista de bloqueio ou firewall." \
                    "    In the device's admin page, look for auto block, block list or firewall." ;;
      achar)    say "    No app ou na página do seu roteador, procure a lista de aparelhos conectados." \
                    "    In your router's app or admin page, look for the list of connected devices." ;;
    esac
    return 0
  fi
  txt="$(marca_info "$m" "$campo")"
  [[ -n "$txt" ]] || return 0
  printf '    %s: %s\n' "$(marca_info "$m" nome)" "$txt"
  [[ "$campo" == "achar" ]] || say "    (Os nomes podem mudar um pouco conforme a versão do sistema do aparelho.)" \
                                  "    (Names may differ slightly depending on the device's software version.)"
}

# escolher_marca -> MARCA ("" = não sei)
escolher_marca() {
  local labels=() m
  for m in "${MARCAS[@]}"; do labels+=("$(marca_info "$m" nome)"); done
  labels+=("$(t 'Não sei / outro' "Don't know / other")")
  echo
  say "Qual é a marca do seu NAS ou aparelho?" "What brand is your NAS or device?"
  menu_select "${labels[@]}"
  MARCA=""
  (( SELECTED_INDEX >= 1 && SELECTED_INDEX <= ${#MARCAS[@]} )) && MARCA="${MARCAS[$((SELECTED_INDEX - 1))]}"
  return 0
}

# ── Diagnóstico quando não acha / diagnosis when nothing is found ────────────

DIAG_IPS=(); DIAG_ABERTAS=(); DIAG_445=(); DIAG_MARCAS=()

# investigar_vizinhos: sonda as portas típicas de cada aparelho que respondeu ao
# ARP durante a busca (a própria busca preenche a tabela de vizinhos).
# investigar_vizinhos: probes the usual ports on every device that answered ARP
# during the scan (the scan itself fills the neighbour table).
investigar_vizinhos() {
  local iface ip tmp n=0
  DIAG_IPS=(); DIAG_ABERTAS=(); DIAG_445=(); DIAG_MARCAS=()
  iface="$(ip -o -4 route show to default 2>/dev/null | awk '{print $5; exit}')"
  [[ -n "$iface" ]] || return 0
  tmp="$(mktemp -d)" || return 0
  while read -r ip; do
    [[ -n "$ip" && "$ip" != "$SCAN_SELF_IP" ]] || continue
    (
      local p r ab="" s445
      for p in 135 139 "${PORTAS_PAINEL[@]}"; do
        [[ "$(sondar_porta "$ip" "$p" 1)" == "aberta" ]] && ab="$ab $p"
      done
      s445="$(sondar_porta "$ip" 445 2)"
      printf '%s|%s|%s\n' "$ip" "${ab# }" "$s445" > "$tmp/$ip"
    ) &
    n=$((n + 1))
    (( n % 32 == 0 )) && wait
  done < <(ip -4 neigh show dev "$iface" 2>/dev/null | awk '/lladdr/ && $NF != "FAILED" {print $1}')
  wait
  local f linha ab s
  for f in "$tmp"/*; do
    [[ -f "$f" ]] || continue
    IFS='|' read -r ip ab s < "$f"
    identificar_marca "$ip" "$ab" sondado
    DIAG_IPS+=("$ip"); DIAG_ABERTAS+=("$ab"); DIAG_445+=("$s"); DIAG_MARCAS+=("$MARCA")
  done
  rm -rf "$tmp"
}

# tela_nao_achou -> mostra as causas prováveis, da mais provável para a menos
tela_nao_achou() {
  echo
  if [[ "${1:-}" == "fora_da_lista" ]]; then
    say "Vamos ver por que o seu não aparece." "Let's see why yours does not show up."
  else
    say "Não encontrei nenhum NAS ou computador compartilhando pastas na sua rede." \
        "I found no NAS or computer sharing folders on your network."
  fi
  if [[ -z "$SCAN_PREFIX" ]]; then
    echo
    say "Este computador não está conectado a nenhuma rede. Confira o cabo ou o Wi-Fi." \
        "This computer is not connected to any network. Check the cable or the Wi-Fi."
    return 0
  fi
  say "Investigando o motivo (leva até 30 segundos)..." "Looking into why (takes up to 30 seconds)..."
  investigar_vizinhos

  local achados=0 i m ab s tipo
  echo
  for i in "${!DIAG_IPS[@]}"; do
    m="${DIAG_MARCAS[$i]}"; ab=" ${DIAG_ABERTAS[$i]} "; s="${DIAG_445[$i]}"
    tipo="$(marca_info "$m" tipo)"
    [[ "$s" == "aberta" ]] && continue
    if [[ "$tipo" == "pc" ]]; then
      printf '%s %s %s\n' "$(t '- Em' '- At')" "${DIAG_IPS[$i]}" \
        "$(t "há $(descrever_aparelho "$m"). Se a pasta está nele, ligue o compartilhamento de arquivos:" \
             "there is $(descrever_aparelho "$m"). If the folder is on it, turn file sharing on:")"
      instrucoes_marca "$m" smb
      achados=$((achados + 1))
    elif [[ "$ab" == *" 139 "* ]]; then
      printf '%s %s %s\n' "$(t '- Em' '- At')" "${DIAG_IPS[$i]}" \
        "$(t "há $(descrever_aparelho "$m") que só fala a versão antiga e insegura do protocolo (SMB1). Ative o SMB2 ou SMB3 nele; se não der, o menu Avançado consegue conectar assim mesmo." \
             "there is $(descrever_aparelho "$m") that only speaks the old, insecure protocol version (SMB1). Turn on SMB2 or SMB3 on it; if that is not possible, the Advanced menu can still connect.")"
      instrucoes_marca "$m" smb
      achados=$((achados + 1))
    elif [[ "$tipo" == "nas" && "$s" == "recusada" ]]; then
      printf '%s %s %s\n' "$(t '- Em' '- At')" "${DIAG_IPS[$i]}" \
        "$(t "há $(descrever_aparelho "$m"), mas o compartilhamento de pastas (SMB) está desligado nele." \
             "there is $(descrever_aparelho "$m"), but folder sharing (SMB) is turned off on it.")"
      instrucoes_marca "$m" smb
      achados=$((achados + 1))
    elif [[ "$tipo" == "nas" ]]; then
      printf '%s %s %s\n' "$(t '- Em' '- At')" "${DIAG_IPS[$i]}" \
        "$(t "há $(descrever_aparelho "$m"), mas ele não aceita conexão de pastas deste computador. Ou o SMB está desligado, ou o aparelho bloqueou este computador (bloqueio automático depois de senhas erradas, ou firewall)." \
             "there is $(descrever_aparelho "$m"), but it does not accept folder connections from this computer. Either SMB is off, or the device blocked this computer (auto block after wrong passwords, or a firewall).")"
      instrucoes_marca "$m" smb
      instrucoes_marca "$m" bloqueio
      achados=$((achados + 1))
    elif [[ "$tipo" == "router" ]]; then
      printf '%s %s\n' "$(t '- Seu roteador' '- Your router')" \
        "$(t "($(marca_info "$m" nome), em ${DIAG_IPS[$i]}) também pode compartilhar um HD ou pendrive ligado na USB, se for o seu caso:" \
             "($(marca_info "$m" nome), at ${DIAG_IPS[$i]}) can also share a disk or USB stick plugged into it, if that is your case:")"
      instrucoes_marca "$m" smb
    fi
  done

  # Aparelhos que se anunciam com pastas mas não respondem daqui.
  # Devices that announce folders but do not answer from here.
  if [[ -n "$MDNS_CACHE" ]]; then
    local nome end
    while IFS=';' read -r _ _ _ nome _ _ _ end _; do
      [[ -n "$end" && "$end" != "$SCAN_SELF_IP" ]] || continue
      porta_aberta "$end" 445 2 && continue
      nome="$(mdns_texto "$nome")"
      printf '%s\n' "$(t "- \"$nome\" se anuncia na rede com pastas compartilhadas (endereço $end), mas não consegui falar com ele: pode estar em outra rede, atrás de um firewall ou ainda ligando." \
                         "- \"$nome\" announces shared folders on the network (address $end), but I could not reach it: it may be on another network, behind a firewall, or still starting.")"
      achados=$((achados + 1))
    done < <(grep ';_smb._tcp;' <<< "$MDNS_CACHE" | grep ';IPv4;' | sort -u -t';' -k8,8 || true)
  fi

  if [[ -n "$SCAN_PLEN" ]] && (( SCAN_PLEN < 24 )); then
    say "- Sua rede é grande e eu só procurei perto do seu endereço ($SCAN_PREFIX.x). Se você sabe o nome ou o endereço do NAS, digite." \
        "- Your network is large and I only searched near your own address ($SCAN_PREFIX.x). If you know the NAS's name or address, type it in."
    achados=$((achados + 1))
  fi

  if (( achados == 0 )); then
    say "Nada respondeu. As causas mais comuns:" "Nothing answered. The most common causes:"
    say "  1. O NAS está desligado ou ainda ligando (depois de uma queda de energia ele pode levar vários minutos)." \
        "  1. The NAS is off or still starting (after a power cut it can take several minutes)."
    say "  2. Este computador está em outra rede: Wi-Fi de visitantes, outro roteador, cabo em outra rede ou VPN ligada." \
        "  2. This computer is on another network: guest Wi-Fi, another router, a cable to another network, or a VPN."
    say "  3. O Wi-Fi isola os aparelhos entre si (comum em redes de visitantes e em alguns roteadores de operadora)." \
        "  3. The Wi-Fi keeps devices apart from each other (common on guest networks and some ISP routers)."
    echo
    say "Se a pasta está num computador:" "If the folder is on a computer:"
    instrucoes_marca windows smb
    instrucoes_marca mac smb
  fi
  return 0
}

# esperar_servidor -> 0 quando algum servidor aparece
esperar_servidor() {
  local fim=$(( $(date +%s) + 900 )) _
  echo
  say "Vou procurar a cada 10 segundos, por até 15 minutos. Aperte ENTER para parar." \
      "I will search every 10 seconds, for up to 15 minutes. Press ENTER to stop."
  while (( $(date +%s) < fim )); do
    escanear_rede "$SCAN_PREFIX"
    if (( ${#SCAN_HOSTS[@]} > 0 )); then
      echo
      say "Apareceu!" "It showed up!"
      return 0
    fi
    printf '.'
    if read -r -t 10 _; then echo; return 1; fi
  done
  echo
  say "Passaram 15 minutos e nada apareceu." "15 minutes went by and nothing showed up."
  return 1
}

# como_achar_endereco
como_achar_endereco() {
  escolher_marca
  echo
  instrucoes_marca "$MARCA" achar
  [[ -n "$MARCA" ]] && instrucoes_marca "" achar
  return 0
}

# testar_endereco <servidor> -> 0 se dá para conectar; senão explica o motivo
testar_endereco() {
  local srv="$1" s ip ab="" p
  SUGESTAO_LOCAL=""
  if ! e_ipv4 "$srv"; then
    ip="$(timeout 3 getent hosts "$srv" 2>/dev/null | awk '{print $1; exit}' || true)"
    if [[ -z "$ip" ]]; then
      echo
      say "Não conheço o nome \"$srv\" nesta rede." "I don't know the name \"$srv\" on this network."
      if [[ "$srv" != *.* ]] && timeout 3 getent hosts "$srv.local" &>/dev/null; then
        say "  Mas \"$srv.local\" funciona." "  But \"$srv.local\" works."
        SUGESTAO_LOCAL="$srv.local"
      else
        say "  Tente com .local no fim (ex.: $srv.local) ou use o endereço numérico." \
            "  Try it with .local at the end (e.g. $srv.local) or use the numeric address."
      fi
      return 1
    fi
  else
    ip="$srv"
  fi
  s="$(sondar_porta "$ip" 445 3)"
  [[ "$s" == "aberta" ]] && return 0
  for p in 135 139 "${PORTAS_PAINEL[@]}"; do
    [[ "$(sondar_porta "$ip" "$p" 1)" == "aberta" ]] && ab="$ab $p"
  done
  identificar_marca "$ip" "${ab# }" sondado
  echo
  if [[ " $ab " == *" 139 "* ]]; then
    say "O aparelho responde, mas só fala a versão antiga e insegura do protocolo (SMB1). Ative o SMB2 ou SMB3 nele, ou use o menu Avançado." \
        "The device answers, but only speaks the old, insecure protocol version (SMB1). Turn on SMB2 or SMB3 on it, or use the Advanced menu."
    instrucoes_marca "$MARCA" smb
  elif [[ "$s" == "recusada" ]]; then
    say "O aparelho responde, mas o compartilhamento de pastas (SMB) está desligado nele." \
        "The device answers, but folder sharing (SMB) is turned off on it."
    instrucoes_marca "$MARCA" smb
  elif [[ -n "$ab" ]] || ping -c1 -W1 "$ip" &>/dev/null; then
    say "O aparelho responde, mas recusou a conexão de pastas deste computador: SMB desligado, bloqueio automático depois de senhas erradas, ou firewall." \
        "The device answers, but refused the folder connection from this computer: SMB off, auto block after wrong passwords, or a firewall."
    instrucoes_marca "$MARCA" smb
    instrucoes_marca "$MARCA" bloqueio
  else
    say "O endereço não responde: o aparelho está desligado, ainda ligando, ou em outra rede." \
        "The address does not answer: the device is off, still starting, or on another network."
  fi
  return 1
}

# ler_endereco -> SERVIDOR (vazio = voltar)
ler_endereco() {
  local s=""
  SERVIDOR=""
  while true; do
    echo
    read -rp "$(t 'Nome ou endereço do NAS (ENTER volta): ' 'NAS name or address (ENTER goes back): ')" s || true
    s="${s//\\//}"; s="${s#//}"; s="${s#/}"; s="${s%%/*}"
    [[ -n "$s" ]] || return 0
    if testar_endereco "$s"; then SERVIDOR="$s"; return 0; fi
    if [[ -n "$SUGESTAO_LOCAL" ]] && sim_nao "Usar \"$SUGESTAO_LOCAL\"?" "Use \"$SUGESTAO_LOCAL\"?" s; then
      s="$SUGESTAO_LOCAL"
      if testar_endereco "$s"; then SERVIDOR="$s"; return 0; fi
    fi
    echo
    menu_select "$(t 'Tentar outro endereço' 'Try another address')" \
                "$(t 'Esperar este aparelho ligar' 'Wait for this device to start')" \
                "$(t 'Voltar' 'Back')"
    case "$SELECTED_INDEX" in
      1) continue ;;
      2)
        local fim=$(( $(date +%s) + 900 )) _
        say "Vou tentar a cada 10 segundos, por até 15 minutos. Aperte ENTER para parar." \
            "I will try every 10 seconds, for up to 15 minutes. Press ENTER to stop."
        while (( $(date +%s) < fim )); do
          if porta_aberta "$s" 445 3; then echo; say "Respondeu!" "It answered!"; SERVIDOR="$s"; return 0; fi
          printf '.'
          if read -r -t 10 _; then break; fi
        done
        echo
        ;;
      *) return 0 ;;
    esac
  done
}

# encontrar_servidor -> SERVIDOR (vazio = voltar)
encontrar_servidor() {
  local tempo=1
  SERVIDOR=""
  local labels=() nomes=() fontes=() h desc outros=() local_n
  while true; do
    labels=(); nomes=(); fontes=(); outros=()
    detectar_prefixo_rede || true
    SCAN_HOSTS=()
    echo
    if [[ -n "$SCAN_PREFIX" ]]; then
      say "Procurando NAS e computadores na sua rede..." "Looking for NAS devices and computers on your network..."
      SCAN_TIMEOUT=$tempo escanear_rede "$SCAN_PREFIX"
    fi

    if (( ${#SCAN_HOSTS[@]} > 0 )); then
      for h in "${SCAN_HOSTS[@]}"; do [[ "$h" != "$SCAN_SELF_IP" ]] && outros+=("$h"); done
      SCAN_HOSTS=(${outros[@]+"${outros[@]}"})
    fi

    if (( ${#SCAN_HOSTS[@]} > 0 )); then
      for h in "${SCAN_HOSTS[@]}"; do
        nome_do_host "$h"
        # Nome NetBIOS (ou nenhum): se <nome>.local resolve para o mesmo
        # endereço, ele serve de endereço de montagem e sobrevive à troca de IP.
        # NetBIOS name (or none): if <name>.local resolves to the same address,
        # it can be the mount address and survives an IP change.
        if [[ "$HOST_NAME_SRC" != "dns" ]]; then
          local_n=""
          if [[ -n "$HOST_NAME" ]]; then
            local_n="${HOST_NAME,,}.local"
          else
            coletar_mdns
            local_n="$(awk -F';' -v ip="$h" '$3 == "IPv4" && $8 == ip {print $7; exit}' <<< "$MDNS_CACHE" || true)"
          fi
          if [[ -n "$local_n" && "$(timeout 3 getent hosts "$local_n" 2>/dev/null | awk '{print $1; exit}' || true)" == "$h" ]]; then
            HOST_NAME="$local_n"; HOST_NAME_SRC="dns"
          fi
        fi
        nomes+=("$HOST_NAME"); fontes+=("$HOST_NAME_SRC")
        identificar_marca "$h"
        desc=""
        [[ -n "$MARCA" ]] && desc=": $(descrever_aparelho "$MARCA")"
        if [[ -n "$HOST_NAME" ]]; then labels+=("$HOST_NAME$desc ($h)"); else labels+=("$h$desc"); fi
      done
      local n=${#labels[@]}
      labels+=("$(t 'O meu não está na lista' 'Mine is not on the list')" \
               "$(t 'Digitar o nome ou o endereço' 'Type the name or address')" \
               "$(t 'Voltar' 'Back')")
      echo
      say "Encontrei estes. Qual é o seu?" "I found these. Which one is yours?"
      menu_select "${labels[@]}"
      local k="$SELECTED_INDEX"
      if (( k >= 1 && k <= n )); then
        SERVIDOR="${SCAN_HOSTS[$((k - 1))]}"
        if [[ -n "${nomes[$((k - 1))]}" && "${fontes[$((k - 1))]}" == "dns" ]]; then
          SERVIDOR="${nomes[$((k - 1))]}"
          say "Vou usar o nome \"$SERVIDOR\", que continua valendo se o endereço do NAS mudar." \
              "I will use the name \"$SERVIDOR\", which keeps working if the NAS's address changes."
        else
          say "Este aparelho não tem um nome que este computador reconheça, então vou usar o endereço $SERVIDOR. Se o roteador trocar esse endereço, a pasta para de conectar: reserve o endereço no roteador (procure por \"reserva de DHCP\" ou \"IP fixo\")." \
              "This device has no name this computer recognises, so I will use the address $SERVIDOR. If the router changes that address the folder stops connecting: reserve the address on the router (look for \"DHCP reservation\" or \"static IP\")."
        fi
        return 0
      elif (( k == n + 2 )); then
        ler_endereco; [[ -n "$SERVIDOR" ]] && return 0; continue
      elif (( k != n + 1 )); then
        return 0
      fi
    fi

    if (( ${#SCAN_HOSTS[@]} > 0 )); then tela_nao_achou fora_da_lista; else tela_nao_achou; fi
    echo
    menu_select "$(t 'Esperar o NAS ligar' 'Wait for the NAS to start')" \
                "$(t 'Procurar de novo, com mais tempo' 'Search again, more slowly')" \
                "$(t 'Digitar o nome ou o endereço' 'Type the name or address')" \
                "$(t 'Como descobrir o endereço do NAS' "How to find the NAS's address")" \
                "$(t 'Voltar' 'Back')"
    case "$SELECTED_INDEX" in
      1) esperar_servidor || true ;;
      2) tempo=3 ;;
      3) ler_endereco; [[ -n "$SERVIDOR" ]] && return 0 ;;
      4) como_achar_endereco; echo; read -rp "$(msg press_enter)" _ || true ;;
      *) return 0 ;;
    esac
  done
}

# explicar_falha_login <saida do smbclient> <tentativa>
explicar_falha_login() {
  local out="$1" n="$2"
  case "$out" in
    *NT_STATUS_LOGON_FAILURE*|*NT_STATUS_WRONG_PASSWORD*|*NT_STATUS_NO_SUCH_USER*)
      say "Usuário ou senha errados." "Wrong user name or password."
      (( n >= 2 )) && say "  Cuidado: muitos NAS bloqueiam o computador depois de algumas senhas erradas seguidas." \
                          "  Careful: many NAS devices block the computer after a few wrong passwords in a row."
      ;;
    *NT_STATUS_ACCOUNT_LOCKED_OUT*|*NT_STATUS_ACCOUNT_DISABLED*)
      say "Esta conta está bloqueada ou desativada no NAS. Libere-a no painel do NAS." \
          "This account is locked or disabled on the NAS. Unlock it in the NAS's admin page." ;;
    *NT_STATUS_ACCESS_DENIED*)
      say "O NAS recusou este usuário. Confira no painel se ele tem permissão para usar o compartilhamento de pastas (SMB)." \
          "The NAS refused this user. Check in its admin page that the user may use folder sharing (SMB)." ;;
    *"protocol negotiation failed"*|*NT_STATUS_INVALID_NETWORK_RESPONSE*|*NT_STATUS_NOT_SUPPORTED*)
      say "O aparelho não aceitou nenhuma versão do protocolo que este computador fala, nem a 1.0. Ative o SMB2 ou SMB3 nele." \
          "The device accepted none of the protocol versions this computer speaks, not even 1.0. Turn on SMB2 or SMB3 on it." ;;
    *NT_STATUS_CONNECTION_REFUSED*|*NT_STATUS_IO_TIMEOUT*|*NT_STATUS_HOST_UNREACHABLE*|*NT_STATUS_CONNECTION_RESET*|*NT_STATUS_CONNECTION_DISCONNECTED*)
      say "O NAS parou de responder ou bloqueou este computador (bloqueio automático depois de senhas erradas)." \
          "The NAS stopped answering or blocked this computer (auto block after wrong passwords)." ;;
    *)
      say "Não consegui entrar. Detalhes técnicos:" "Could not log in. Technical details:"
      echo "$out" | sed 's/^/    /' | head -n 4 ;;
  esac
}

# entrou_como_visitante <servidor>
# Muitos NAS (Samba com "map to guest = bad user") aceitam usuário ou senha
# errados como visitante. Se um usuário inventado vê exatamente as mesmas
# pastas, a lista não prova que a senha está certa.
# Many NAS devices (Samba with "map to guest = bad user") take a wrong user or
# password as a guest. If a made-up user sees exactly the same folders, the
# listing does not prove the password is right.
entrou_como_visitante() {
  local srv="$1" antes=("${SHARE_LIST[@]}") coment=("${SHARE_COMMENTS[@]}") saida="$LIST_OUTPUT" rc=0 igual=1
  listar_shares "$srv" "smbwizard-$RANDOM$RANDOM" "x$RANDOM$RANDOM" "" || rc=$?
  if (( rc != 0 )) || [[ "${SHARE_LIST[*]-}" != "${antes[*]}" ]]; then igual=0; fi
  SHARE_LIST=("${antes[@]}"); SHARE_COMMENTS=("${coment[@]}"); LIST_OUTPUT="$saida"
  (( igual == 1 ))
}

# sondar_publicas <servidor> -> PUB_SHARES, PUB_ACESSO
# Lista as pastas que um visitante vê e, em cada uma, testa a leitura (ls) e a
# escrita (cria e apaga na hora uma pasta oculta .smb-wizard-teste-N).
# Lists the folders a guest can see and tests reading (ls) and writing (creates
# and immediately removes a hidden .smb-wizard-teste-N folder) on each one.
sondar_publicas() {
  local srv="$1" sh marca out
  local auth=(-N)
  PUB_SHARES=(); PUB_ACESSO=()
  if ! listar_shares "$srv" "" "" ""; then
    # Alguns servidores recusam a sessão anônima mas aceitam o usuário guest.
    # Some servers refuse the anonymous session but take the guest user.
    listar_shares "$srv" "guest%" "" "" || return 0
    auth=(-U "guest%")
  fi
  for sh in "${SHARE_LIST[@]}"; do
    out="$(timeout 15 smbclient "//$srv/$sh" "${auth[@]}" ${SMBC_EXTRA[@]+"${SMBC_EXTRA[@]}"} -c 'ls' 2>&1 || true)"
    [[ "$out" == *NT_STATUS* || -z "$out" ]] && continue
    marca=".smb-wizard-teste-$RANDOM"
    out="$(timeout 15 smbclient "//$srv/$sh" "${auth[@]}" ${SMBC_EXTRA[@]+"${SMBC_EXTRA[@]}"} -c "mkdir $marca" 2>&1 || true)"
    PUB_SHARES+=("$sh")
    if [[ "$out" == *NT_STATUS* ]]; then
      PUB_ACESSO+=("$(t 'só leitura' 'read only')")
    else
      timeout 15 smbclient "//$srv/$sh" "${auth[@]}" ${SMBC_EXTRA[@]+"${SMBC_EXTRA[@]}"} -c "rmdir $marca" &>/dev/null || true
      PUB_ACESSO+=("$(t 'leitura e escrita' 'read and write')")
    fi
  done
  SHARE_LIST=(); SHARE_COMMENTS=()
  return 0
}

# ── Conectar / connect ───────────────────────────────────────────────────────

assistente_conectar() {
  if ! command -v mount.cifs &>/dev/null || ! command -v smbclient &>/dev/null; then
    echo
    say "Para conectar pastas da rede falta instalar dois programas (cifs-utils e smbclient). Abra o smb-wizard de novo e aceite a instalação, ou instale pelo gerenciador do sistema." \
        "Two programs are missing to connect network folders (cifs-utils and smbclient). Start smb-wizard again and accept the install, or install them with your system's package manager."
    return
  fi

  encontrar_servidor
  [[ -n "$SERVIDOR" ]] || return 0
  local SERVER="$SERVIDOR" i
  CONECTADAS_AGORA=(); SMBC_EXTRA=(); SMB1_SERVIDOR=0; VERSAO_ESCOLHIDA=""

  # Pastas públicas primeiro: não pedem senha e são as mais simples de conectar.
  # Public folders first: no password needed, the simplest ones to connect.
  echo
  say "Vendo se este NAS tem pastas abertas a visitantes, que não pedem senha..." \
      "Checking whether this NAS has folders open to guests, which need no password..."
  sondar_publicas "$SERVER"
  if (( ${#PUB_SHARES[@]} > 0 )); then
    echo
    say "Encontrei pastas abertas a visitantes:" "I found folders open to guests:"
    for i in "${!PUB_SHARES[@]}"; do echo "    - ${PUB_SHARES[$i]}: ${PUB_ACESSO[$i]}"; done
    say "  Qualquer pessoa na sua rede abre essas pastas, sem senha." \
        "  Anyone on your network can open these folders, without a password."
    echo
    menu_select "$(t 'Conectar as pastas públicas primeiro (recomendado)' 'Connect the public folders first (recommended)')" \
                "$(t 'Pular e entrar com usuário e senha' 'Skip them and log in with a user and password')" \
                "$(t 'Voltar' 'Back')"
    case "$SELECTED_INDEX" in
      1)
        SHARE_LIST=("${PUB_SHARES[@]}"); SHARE_COMMENTS=("${PUB_ACESSO[@]}")
        conectar_pastas "$SERVER" "" "" ""
        echo
        sim_nao "Quer conectar também pastas que pedem usuário e senha?" \
                "Do you also want folders that need a user name and password?" n || return 0
        ;;
      2) ;;
      *) return 0 ;;
    esac
  else
    say "Nenhuma pasta aberta a visitantes. Vamos entrar com usuário e senha." \
        "No folder is open to guests. Let's log in with a user name and password."
  fi

  # Login: a própria listagem das pastas confere a senha.
  # Login: listing the folders is what checks the password.
  local USERNAME="" PASSWORD="" DOMAIN="" tentativa=1 rc
  while true; do
    echo
    say "Usuário e senha do NAS (os mesmos que você usa para abrir as pastas dele):" \
        "The NAS's user name and password (the ones you use to open its folders):"
    read -rp "$(t '  Usuário: ' '  User: ')" USERNAME || return 0
    read -rsp "$(t '  Senha: ' '  Password: ')" PASSWORD || true
    echo
    DOMAIN=""
    if [[ "$USERNAME" == *\\* ]]; then DOMAIN="${USERNAME%%\\*}"; USERNAME="${USERNAME#*\\}"; fi
    if [[ -z "$USERNAME" ]]; then
      say "O usuário é obrigatório. Para acesso de visitante, use o menu Avançado." \
          "The user name is required. For guest access, use the Advanced menu."
      continue
    fi
    rc=0
    listar_shares "$SERVER" "$USERNAME" "$PASSWORD" "$DOMAIN" || rc=$?
    if (( rc == 0 )) && entrou_como_visitante "$SERVER"; then
      echo
      say "O NAS deixou entrar, mas como visitante: provavelmente o usuário ou a senha estão errados. Só aparecem as pastas abertas a visitantes." \
          "The NAS let you in, but as a guest: the user name or password is probably wrong. Only the folders open to guests show up."
      menu_select "$(t 'Digitar de novo' 'Type them again')" "$(t 'Seguir assim mesmo' 'Carry on anyway')" "$(t 'Voltar' 'Back')"
      case "$SELECTED_INDEX" in
        1) tentativa=$((tentativa + 1)); (( tentativa > 3 )) && return 0; continue ;;
        2) ;;
        *) return 0 ;;
      esac
    fi
    (( rc == 0 )) && break
    echo
    if (( rc == 2 )); then
      say "O login funcionou, mas esse usuário não vê nenhuma pasta compartilhada. No painel do NAS, dê a ele permissão nas pastas." \
          "The login worked, but this user sees no shared folder. In the NAS's admin page, give the user access to the folders."
    else
      explicar_falha_login "$LIST_OUTPUT" "$tentativa"
    fi
    if (( tentativa >= 3 )); then
      say "Parei depois de 3 tentativas, para o NAS não bloquear este computador." \
          "I stopped after 3 attempts, so the NAS does not block this computer."
      return
    fi
    sim_nao "Tentar de novo?" "Try again?" s || return 0
    tentativa=$((tentativa + 1))
  done

  # O que já foi conectado como público nesta rodada sai da lista.
  # What was already connected as public in this run leaves the list.
  if (( ${#CONECTADAS_AGORA[@]} > 0 )); then
    local resto=() coment=() c
    for i in "${!SHARE_LIST[@]}"; do
      for c in "${CONECTADAS_AGORA[@]}"; do [[ "$c" == "${SHARE_LIST[$i]}" ]] && continue 2; done
      resto+=("${SHARE_LIST[$i]}"); coment+=("${SHARE_COMMENTS[$i]}")
    done
    SHARE_LIST=(${resto[@]+"${resto[@]}"}); SHARE_COMMENTS=(${coment[@]+"${coment[@]}"})
    (( ${#SHARE_LIST[@]} > 0 )) || { say "Não sobrou pasta para conectar." "No folder left to connect."; return 0; }
  fi
  conectar_pastas "$SERVER" "$USERNAME" "$PASSWORD" "$DOMAIN"
}

# conectar_pastas <servidor> <usuário|""> <senha> <domínio>
# A partir de SHARE_LIST (e SHARE_COMMENTS): escolher, onde aparecem, conflitos,
# quem abre, Docker, resumo e conexão. Usuário vazio = pastas de visitante.
# From SHARE_LIST (and SHARE_COMMENTS): pick, location, conflicts, who opens,
# Docker, summary and connection. Empty user = guest folders.
conectar_pastas() {
  local SERVER="$1" USERNAME="$2" PASSWORD="$3" DOMAIN="$4"
  # Pastas / folders
  secao "$(t 'Pastas' 'Folders')"
  say "Quais pastas você quer neste computador?" "Which folders do you want on this computer?"
  msg deps_hint; echo
  local slabels=() i
  for i in "${!SHARE_LIST[@]}"; do
    if [[ -z "$USERNAME" ]]; then
      slabels+=("${SHARE_LIST[$i]} (${SHARE_COMMENTS[$i]})")
    elif [[ -n "${SHARE_COMMENTS[$i]}" ]]; then slabels+=("${SHARE_LIST[$i]} ($(t 'descrição' 'description'): ${SHARE_COMMENTS[$i]})")
    else slabels+=("${SHARE_LIST[$i]}"); fi
  done
  menu_multiselect "${slabels[@]}"
  local escolhidas=()
  for i in ${SELECTED_INDEXES[@]+"${SELECTED_INDEXES[@]}"}; do escolhidas+=("${SHARE_LIST[$((i - 1))]}"); done
  if (( ${#escolhidas[@]} == 0 )); then
    say "Nenhuma pasta escolhida." "No folder chosen."
    return
  fi

  # Onde aparecem / where they show up
  local base="$MOUNT_BASE" sh mps=()
  while true; do
    mps=()
    for sh in "${escolhidas[@]}"; do mps+=("$base/$(nome_pasta "$sh")"); done
    echo
    say "Elas vão aparecer neste computador em:" "They will show up on this computer at:"
    for i in "${!mps[@]}"; do echo "    ${mps[$i]}"; done
    menu_select "$(t 'Sim, nesses lugares (recomendado)' 'Yes, there (recommended)')" \
                "$(t 'Escolher outra pasta' 'Pick another folder')"
    (( SELECTED_INDEX == 2 )) || break
    local b=""
    read -rp "$(t 'Pasta onde elas vão ficar: ' 'Folder to put them in: ')" b || true
    [[ -n "$b" ]] && base="$(realpath -m "$b")"
  done

  # Conflitos: conexão já existente ou pasta com arquivos deste computador.
  # Conflicts: an existing connection, or a folder holding this computer's files.
  local finais=() destinos=() substituir=() mp
  for i in "${!escolhidas[@]}"; do
    sh="${escolhidas[$i]}"; mp="${mps[$i]}"
    if [[ -f "$(unidade_de "$mp")" ]]; then
      echo
      say "Já existe uma pasta da rede conectada em $mp." "There is already a network folder connected at $mp."
      menu_select "$(t 'Substituir a conexão que já existe' 'Replace the existing connection')" \
                  "$(t 'Pular esta pasta' 'Skip this folder')"
      (( SELECTED_INDEX == 1 )) || continue
      finais+=("$sh"); destinos+=("$mp"); substituir+=(1)
    elif [[ -d "$mp" ]] && [[ -n "$(ls -A "$mp" 2>/dev/null)" ]]; then
      echo
      say "A pasta $mp já tem arquivos deste computador. Para não escondê-los, posso guardá-los em $mp-local antes." \
          "The folder $mp already holds files from this computer. So they are not hidden, I can move them to $mp-local first."
      menu_select "$(t "Guardar em $mp-local e continuar (recomendado)" "Move them to $mp-local and continue (recommended)")" \
                  "$(t 'Pular esta pasta' 'Skip this folder')"
      (( SELECTED_INDEX == 1 )) || continue
      finais+=("$sh"); destinos+=("$mp"); substituir+=(2)
    else
      finais+=("$sh"); destinos+=("$mp"); substituir+=(0)
    fi
  done
  (( ${#finais[@]} > 0 )) || { say "Nada a fazer." "Nothing to do."; return; }

  perguntar_dono

  # Fica em casa ou sai de casa: guardião ou sob demanda.
  # Stays home or travels: guard or on demand.
  local modo=4
  echo
  say "Este computador fica sempre na rede do NAS?" "Does this computer always stay on the NAS's network?"
  menu_select "$(t 'Sim, fica sempre aqui (computador de mesa, servidor, Raspberry Pi)' 'Yes, it always stays here (desktop, server, Raspberry Pi)')" \
              "$(t 'Não, ele sai de casa (notebook, Steam Deck): conectar só quando eu abrir a pasta' 'No, it leaves home (laptop, Steam Deck): connect only when I open the folder')"
  (( SELECTED_INDEX == 2 )) && modo=5

  # Versão do SMB: negociada, salvo aparelho que só fala a 1.0.
  # SMB version: negotiated, unless the device only speaks 1.0.
  local versao="${VERSAO_ESCOLHIDA:-default}"
  if (( SMB1_SERVIDOR == 1 )) && [[ "$versao" != "1.0" ]]; then
    aceitar_smb1 || { say "Cancelado." "Cancelled."; return; }
    versao="1.0"; VERSAO_ESCOLHIDA="1.0"
  fi

  DEP_SERVICES=""
  if (( modo == 4 )) && detectar_docker; then
    echo
    say "Algum contêiner do Docker usa essas pastas?" "Does any Docker container use these folders?"
    say "  (Se usar, o Docker passa a esperar as pastas no boot. Dá para mudar depois.)" \
        "  (If so, Docker will wait for the folders at boot. You can change it later.)"
    menu_select "$(t 'Sim' 'Yes')" "$(t 'Não' 'No')" "$(t 'Não sei' "Don't know")"
    (( SELECTED_INDEX == 1 )) && DEP_SERVICES="$DOCKER_UNIT"
  fi

  # Resumo em frases / plain summary
  local lista nas_nome
  nas_nome="$SERVER"
  lista="$(printf '%s, ' "${finais[@]}")"; lista="${lista%, }"
  while true; do
    secao "$(t 'Resumo' 'Summary')"
    say "Vou fazer assim:" "Here is the plan:"
    say "  - Conectar $lista, do NAS $nas_nome." "  - Connect $lista, from the NAS $nas_nome."
    if [[ -z "$USERNAME" ]]; then
      say "  - Sem senha: são pastas abertas a visitantes no NAS." "  - No password: these folders are open to guests on the NAS."
    else
      say "  - No NAS, entra como $USERNAME." "  - On the NAS, it logs in as $USERNAME."
    fi
    say "  - Elas aparecem em $base." "  - They show up under $base."
    if [[ -n "$MOUNT_OWNER" ]]; then
      say "  - Neste computador, só $MOUNT_OWNER (e o administrador) abre os arquivos." "  - On this computer, only $MOUNT_OWNER (and the administrator) may open the files."
    else
      say "  - Neste computador, todos os usuários e programas abrem os arquivos." "  - On this computer, every user and program may open the files."
    fi
    if (( modo == 5 )); then
      say "  - Elas conectam só quando alguém abre a pasta e se soltam depois de 10 minutos sem uso. Fora de casa, nada fica travado." \
          "  - They connect only when someone opens the folder and let go after 10 idle minutes. Away from home, nothing hangs."
    else
      say "  - Se o NAS desligar, este computador liga normalmente e as pastas voltam sozinhas quando ele voltar." \
          "  - If the NAS goes down, this computer still starts normally and the folders come back by themselves."
    fi
    [[ "$versao" == "1.0" ]] && say "  - Com o SMB 1.0, que este aparelho exige." "  - With SMB 1.0, which this device requires."
    [[ -n "$DEP_SERVICES" ]] && say "  - O Docker espera as pastas antes de ligar os contêineres." "  - Docker waits for the folders before starting containers."
    echo
    menu_select "$(t 'Conectar' 'Connect')" "$(t 'Ver os detalhes técnicos' 'Show the technical details')" "$(t 'Cancelar' 'Cancel')"
    case "$SELECTED_INDEX" in
      1) break ;;
      2)
        echo
        for i in "${!finais[@]}"; do echo "    //$SERVER/${finais[$i]} -> ${destinos[$i]}"; done
        echo "    Options=$( [[ -z "$USERNAME" ]] && echo guest || echo 'credentials=/etc/samba-cred-...'),vers=$versao,iocharset=utf8,$(opcoes_permissao "$MOUNT_OWNER"),_netdev,nofail"
        if (( modo == 5 )); then
          echo "    $(boot_mode_label 5), .automount TimeoutIdleSec=$AUTO_IDLE"
        else
          echo "    $(boot_mode_label 4), smb-wizard-guard.timer"
        fi
        echo "    RequiresMountsFor: ${DEP_SERVICES:-$(t 'nenhum' 'none')}"
        echo "    $(t 'Credenciais' 'Credentials'): /etc/samba-cred-*.cred (0600, root)"
        ;;
      *) say "Cancelado." "Cancelled."; return ;;
    esac
  done

  local LOG; LOG="$(mktemp /tmp/smb-wizard-XXXXXX.log)"
  local feitas=() antes
  secao "$(t 'Conectando' 'Connecting')"
  for i in "${!finais[@]}"; do
    sh="${finais[$i]}"; mp="${destinos[$i]}"
    printf '  %s%s ...%s' "$C_D" "$sh" "$C_0"
    if [[ "${substituir[$i]}" == 1 ]]; then
      coletar_montagens
      local k
      SELECTED_UNITS=(); SELECTED_WHERES=(); SELECTED_CREDS=()
      for k in "${!UNIT_FILES[@]}"; do
        if [[ "${WHERES[$k]}" == "$mp" ]]; then
          SELECTED_UNITS=("${UNIT_FILES[$k]}"); SELECTED_WHERES=("$mp"); SELECTED_CREDS=("${CREDS[$k]}")
        fi
      done
      (( ${#SELECTED_UNITS[@]} > 0 )) && remover_selecionadas >> "$LOG" 2>&1
    elif [[ "${substituir[$i]}" == 2 ]]; then
      {
        sudo mkdir -p "$mp-local"
        liberar_pasta "$mp"
        sudo find "$mp" -mindepth 1 -maxdepth 1 -exec mv -t "$mp-local"/ {} +
      } >> "$LOG" 2>&1
    fi
    antes="$(wc -l < "$LOG")"
    local ok=0
    if PROV_AUTO_ROLLBACK=1 provisionar_montagem \
         "$SERVER" "$sh" "$mp" "$USERNAME" "$PASSWORD" "$DOMAIN" \
         "$versao" "$modo" 30 0 "$DEP_SERVICES" >> "$LOG" 2>&1 < /dev/null; then
      ok=1
    elif [[ "$versao" == "default" ]] && erro_de_versao "$(tail -n +"$((antes + 1))" "$LOG")"; then
      # Recusou pela versão do SMB: descobrir qual ele aceita e tentar de novo.
      # Refused over the SMB version: find out which one it takes and retry.
      printf '\r'; tput el 2>/dev/null || true
      printf '  %s%s: %s%s' "$C_D" "$sh" "$(t 'testando as versões do SMB...' 'trying SMB versions...')" "$C_0"
      if testar_versoes "$SERVER" "$sh" "$USERNAME" "$PASSWORD" "$DOMAIN" \
         && { [[ "$VERSAO_OK" != "1.0" ]] || { printf '\n'; aceitar_smb1; }; }; then
        versao="$VERSAO_OK"; VERSAO_ESCOLHIDA="$VERSAO_OK"
        echo "== $(t 'nova tentativa com' 'retrying with') vers=$versao" >> "$LOG"
        PROV_AUTO_ROLLBACK=1 provisionar_montagem \
          "$SERVER" "$sh" "$mp" "$USERNAME" "$PASSWORD" "$DOMAIN" \
          "$versao" "$modo" 30 0 "$DEP_SERVICES" >> "$LOG" 2>&1 < /dev/null && ok=1
      fi
    fi
    printf '\r'; tput el 2>/dev/null || true
    if (( ok == 1 )); then
      local itens
      itens="$(timeout 40 find "$mp" -mindepth 1 -maxdepth 1 2>/dev/null | wc -l || echo '?')"
      linha_ok "$(t "$sh: conectada, $itens itens, em $mp" "$sh: connected, $itens items, at $mp")$( [[ "$versao" != default ]] && echo " (SMB $versao)")"
      anotar "$(linha_ok "$(t "Conectada: //$SERVER/$sh em $mp" "Connected: //$SERVER/$sh at $mp")")"
      CONECTADAS_AGORA+=("$sh")
      feitas+=("$(unidade_de "$mp")")
      [[ "$itens" == 0 ]] && diagnosticar_vazia "$SERVER" "$sh" "$USERNAME" "$PASSWORD" "$DOMAIN"
    else
      linha_erro "$(t "$sh: não conectou." "$sh: did not connect.")"
      anotar "$(linha_erro "$(t "Não conectou: //$SERVER/$sh" "Did not connect: //$SERVER/$sh")")"
    fi
  done
  # Fecho em uma linha: tudo certo, parte ou nada.
  # One closing line: all fine, some, or none.
  local total=${#finais[@]} certas=${#feitas[@]}
  echo
  if (( certas == total && modo == 5 )); then
    linha_ok "$C_B$(t "Pronto! Tudo configurado: $( (( total == 1 )) && echo 'a pasta conecta' || echo 'as pastas conectam') quando for$( (( total > 1 )) && echo 'em') aberta$( (( total > 1 )) && echo s)." \
                       "Done! All set: the folder$( (( total > 1 )) && echo s) will connect when opened.")$C_0"
  elif (( certas == total )); then
    linha_ok "$C_B$(t "Pronto! $( (( total == 1 )) && echo 'A pasta está conectada' || echo "As $total pastas estão conectadas") e $( (( total == 1 )) && echo 'volta' || echo 'voltam') sozinha$( (( total > 1 )) && echo s) depois de reiniciar." \
                       "Done! $( (( total == 1 )) && echo 'The folder is' || echo "All $total folders are") connected and will come back by themselves after a restart.")$C_0"
  elif (( certas > 0 )); then
    linha_aviso "$(t "$certas de $total pastas conectadas. As outras não conectaram; os detalhes estão no registro abaixo." \
                     "$certas of $total folders connected. The others did not; details are in the log below.")"
  else
    linha_erro "$(t 'Nenhuma pasta conectou. Os detalhes estão no registro abaixo.' 'No folder connected. Details are in the log below.')"
  fi
  como_conferir ${feitas[@]+"${feitas[@]}"}
  echo
  say "Detalhes técnicos desta operação: $LOG" "Technical details of this run: $LOG"
  anotar "    $(t 'Registro' 'Log'): $LOG"
}

# ── Mudar / change ───────────────────────────────────────────────────────────

trocar_senha() {
  local f="$1" cred="$2" what="$3" usuario dominio senha="" rc tentativa=1
  if [[ ",$(grep -m1 '^Options=' "$f" | cut -d= -f2-)," == *,guest,* ]]; then
    say "Esta pasta é aberta a visitantes e não usa senha. Para passar a entrar com usuário e senha, desconecte-a e conecte de novo escolhendo \"Pular e entrar com usuário e senha\"." \
        "This folder is open to guests and uses no password. To log in with a user name and password instead, disconnect it and connect again choosing \"Skip them and log in with a user and password\"."
    return
  fi
  if [[ -z "$cred" ]] || ! sudo test -f "$cred"; then
    say "Não achei o arquivo da senha desta pasta. Use Avançado > Editar." \
        "I could not find this folder's password file. Use Advanced > Edit."
    return
  fi
  usuario="$(sudo grep -m1 '^username=' "$cred" | cut -d= -f2- || true)"
  dominio="$(sudo grep -m1 '^domain=' "$cred" | cut -d= -f2- || true)"
  while true; do
    echo
    read -rsp "$(t "Nova senha do usuário $usuario no NAS: " "New NAS password for user $usuario: ")" senha || true
    echo
    if command -v smbclient &>/dev/null; then
      rc=0
      listar_shares "$(servidor_de "$what")" "$usuario" "$senha" "$dominio" || rc=$?
      if (( rc == 1 )); then
        explicar_falha_login "$LIST_OUTPUT" "$tentativa"
        (( tentativa >= 3 )) && return
        tentativa=$((tentativa + 1))
        sim_nao "Tentar de novo?" "Try again?" s && continue
        return
      fi
    fi
    break
  done
  gravar_credencial "$cred" "$usuario" "$senha" "$dominio"
  remontar_montagens "$f" > /dev/null 2>&1 || true
  linha_ok "$(t 'Senha trocada.' 'Password changed.')"
  anotar "$(linha_ok "$(t "Senha trocada: $what" "Password changed: $what")")"
}

trocar_endereco() {
  local f="$1" what="$2" novo
  echo
  say "Endereço atual: $(servidor_de "$what")" "Current address: $(servidor_de "$what")"
  ler_endereco
  [[ -n "$SERVIDOR" ]] || return 0
  novo="//$SERVIDOR/$(share_de "$what")"
  novo="$(NOVO="$novo" awk '/^What=/ { print "What=" ENVIRON["NOVO"]; next } { print }' "$f")"
  printf '%s\n' "$novo" | sudo tee "$f" > /dev/null
  sudo systemctl daemon-reload
  remontar_montagens "$f" > /dev/null 2>&1 || true
  say "Endereço trocado para $SERVIDOR." "Address changed to $SERVIDOR."
  anotar "$(linha_ok "$(t "Endereço trocado: $novo" "Address changed: $novo")")"
}

assistente_mudar() {
  escolher_pasta "Qual pasta?" "Which folder?"
  (( PASTA_IDX >= 0 )) || return 0
  local f="${UNIT_FILES[$PASTA_IDX]}" what="${WHATS[$PASTA_IDX]}" cred="${CREDS[$PASTA_IDX]}"
  echo
  say "O que mudou?" "What changed?"
  menu_select "$(t 'A senha do NAS mudou' "The NAS's password changed")" \
              "$(t 'Quem pode abrir os arquivos' 'Who may open the files')" \
              "$(t 'Programas que precisam desta pasta' 'Programs that need this folder')" \
              "$(t 'O NAS mudou de endereço ou de nome' "The NAS's address or name changed")" \
              "$(t 'Quando conecta (sempre, ou só quando a pasta é aberta)' 'When it connects (always, or only when the folder is opened)')" \
              "$(t 'Opções técnicas (Avançado)' 'Technical options (Advanced)')" \
              "$(t 'Voltar' 'Back')"
  case "$SELECTED_INDEX" in
    1) trocar_senha "$f" "$cred" "$what" ;;
    2) editar_montagem "$f" 5 ;;
    3) editar_montagem "$f" 4 ;;
    4) trocar_endereco "$f" "$what" ;;
    5) editar_montagem "$f" 3 ;;
    6) editar_montagem "$f" ;;
  esac
  return 0
}

# ── Desconectar / disconnect ─────────────────────────────────────────────────

assistente_desconectar() {
  coletar_montagens
  echo
  if (( ${#UNIT_FILES[@]} == 0 )); then
    say "Nenhuma pasta da rede conectada." "No network folder connected."
    return
  fi
  say "Quais pastas desconectar?" "Which folders should be disconnected?"
  msg deps_hint; echo
  local labels=() i
  for i in "${!UNIT_FILES[@]}"; do labels+=("$(rotulo_pasta "$i")"); done
  menu_multiselect "${labels[@]}"
  (( ${#SELECTED_INDEXES[@]} > 0 )) || { say "Nada escolhido." "Nothing chosen."; return; }

  local afetados="" idx deps d
  SELECTED_UNITS=(); SELECTED_WHERES=(); SELECTED_CREDS=()
  echo
  for i in "${SELECTED_INDEXES[@]}"; do
    idx=$((i - 1))
    SELECTED_UNITS+=("${UNIT_FILES[$idx]}"); SELECTED_WHERES+=("${WHERES[$idx]}"); SELECTED_CREDS+=("${CREDS[$idx]}")
    echo "    $(rotulo_pasta "$idx")"
    deps="$(listar_dependencias "$(basename "${UNIT_FILES[$idx]}" .mount)")"
    for d in $deps; do [[ " $afetados " == *" $d "* ]] || afetados="$afetados $d"; done
  done
  say "Os arquivos continuam no NAS; só deixam de aparecer neste computador." \
      "The files stay on the NAS; they just stop showing up on this computer."
  [[ -n "$afetados" ]] && say "Estes programas deixam de esperar por elas:$afetados" "These programs stop waiting for them:$afetados"
  sim_nao "Desconectar?" "Disconnect?" n || { say "Cancelado." "Cancelled."; return; }
  local LOG; LOG="$(mktemp /tmp/smb-wizard-XXXXXX.log)"
  remover_selecionadas >> "$LOG" 2>&1 || true
  linha_ok "$(t 'Pronto. As pastas foram desconectadas.' 'Done. The folders were disconnected.')"
  say "Detalhes técnicos: $LOG" "Technical details: $LOG"
  local w
  for w in "${SELECTED_WHERES[@]}"; do anotar "$(linha_ok "$(t "Desconectada: $w" "Disconnected: $w")")"; done
  anotar "    $(t 'Registro' 'Log'): $LOG"
}

# ── Verificar e consertar / check and fix ────────────────────────────────────

assistente_consertar() {
  coletar_montagens
  echo
  if (( ${#UNIT_FILES[@]} == 0 )); then
    say "Nenhuma pasta da rede conectada." "No network folder connected."
    return
  fi
  say "Verificando..." "Checking..."
  local i f opts deps d antigo=0 aberto=() remontar=() parados=() automounts=() problemas=0
  for i in "${!UNIT_FILES[@]}"; do
    estado_pasta "${UNIT_FILES[$i]}" "${WHERES[$i]}" "${WHATS[$i]}"
    opts="$(grep -m1 '^Options=' "${UNIT_FILES[$i]}" | cut -d= -f2-)"
    case "$ESTADO" in
      travada|falhou)
        echo "  - $(rotulo_pasta "$i"): $ESTADO_TXT"
        remontar+=("${UNIT_FILES[$i]}"); problemas=$((problemas + 1)) ;;
      esperando)
        echo "  - $(rotulo_pasta "$i"): $ESTADO_TXT ($(t 'ligue o NAS; ela volta sozinha' 'turn the NAS on; it comes back by itself'))" ;;
      desligada)
        if (( $(unit_boot_mode "${UNIT_FILES[$i]}") == 5 )); then
          echo "  - $(rotulo_pasta "$i"): $(t 'o sob demanda está desligado; abrir a pasta não conecta' 'on demand is off; opening the folder does not connect')"
          automounts+=("${UNIT_FILES[$i]}"); problemas=$((problemas + 1))
        fi ;;
    esac
    if (( $(unit_boot_mode "${UNIT_FILES[$i]}") < 4 )); then
      echo "  - $(rotulo_pasta "$i"): $(t 'conectada do jeito antigo, que pode segurar o boot e não volta sozinha' 'connected the old way, which can hold up boot and does not come back by itself')"
      antigo=1; problemas=$((problemas + 1))
    fi
    if [[ ",$opts," == *,noperm,* ]]; then
      echo "  - $(rotulo_pasta "$i"): $(t 'qualquer usuário ou programa deste computador abre os arquivos' 'any user or program on this computer can open the files')"
      aberto+=("${UNIT_FILES[$i]}"); problemas=$((problemas + 1))
    fi
    for d in $(listar_dependencias "$(basename "${UNIT_FILES[$i]}" .mount)"); do
      if ! systemctl is-active -q "$d" && [[ " ${parados[*]-} " != *" $d "* ]]; then
        echo "  - $d $(t 'está parado' 'is stopped')"
        parados+=("$d"); problemas=$((problemas + 1))
      fi
    done
  done
  if (( antigo == 0 )) && grep -qsxF "$GUARD_MARK" "${UNIT_FILES[@]}" && ! systemctl is-active -q "$GUARD_NAME.timer"; then
    say "  - O vigia que reconecta as pastas está desligado." "  - The watcher that reconnects the folders is off."
    antigo=1; problemas=$((problemas + 1))
  fi
  if (( problemas == 0 )); then
    say "Está tudo certo." "Everything is fine."
    return
  fi
  echo
  sim_nao "Consertar tudo isso agora?" "Fix all of this now?" s || return 0
  local LOG; LOG="$(mktemp /tmp/smb-wizard-XXXXXX.log)"
  (( antigo == 1 )) && converter_todas_guardiao >> "$LOG" 2>&1 || true
  if (( ${#aberto[@]} > 0 )); then
    perguntar_dono
    local f
    for f in "${aberto[@]}"; do
      gravar_opcoes "$f" "$(trocar_permissao "$(grep -m1 '^Options=' "$f" | cut -d= -f2-)" "$MOUNT_OWNER")" >> "$LOG" 2>&1
      remontar+=("$f")
    done
    sudo systemctl daemon-reload
  fi
  (( ${#remontar[@]} > 0 )) && remontar_montagens "${remontar[@]}" >> "$LOG" 2>&1 || true
  for d in ${parados[@]+"${parados[@]}"}; do sudo systemctl start "$d" >> "$LOG" 2>&1 || true; done
  for f in ${automounts[@]+"${automounts[@]}"}; do ligar_unidade "$f" >> "$LOG" 2>&1 || true; done
  echo
  say "Feito. Situação agora:" "Done. Status now:"
  ver_pastas
  say "Detalhes técnicos: $LOG" "Technical details: $LOG"
  anotar "$(linha_ok "$(t "Verificar e consertar: $problemas problema(s) tratados" "Check and fix: $problemas problem(s) handled")")"
  anotar "    $(t 'Registro' 'Log'): $LOG"
}

# ── Avançado / advanced ──────────────────────────────────────────────────────

mostrar_ajuda() {
  echo "sudo smb-wizard.sh                              $(t 'assistente' 'wizard')"
  echo "sudo smb-wizard.sh --guard-all                  $(t 'todas as montagens SMB no modo guardião' 'every SMB mount in guard mode')"
  echo "sudo smb-wizard.sh --owner $(t '<usuario|todos>' '<user|all>    ')      $(t 'quem pode usar os arquivos' 'who may use the files')"
  echo "sudo smb-wizard.sh --remount                    $(t 'remonta todas, parando e religando os dependentes' 'remount all, stopping and restarting dependents')"
  echo "sudo smb-wizard.sh --install-guard              $(t 'instala ou atualiza o guardião' 'install or update the guard')"
  echo "sudo smb-wizard.sh --no-clear                   $(t 'assistente sem limpar a tela' 'wizard without clearing the screen')"
  echo "sudo smb-wizard.sh --version"
  echo "$(t 'Ex.' 'E.g.'): sudo smb-wizard.sh --guard-all --owner \"\$USER\" --remount"
}

MODELO_GANCHO='#!/bin/bash
# Roda como root toda vez que pastas da rede voltam.
# Runs as root every time network folders come back.
# $@ = pontos de montagem que voltaram / mount points that came back
for m in "$@"; do
  echo "voltou / back: $m"
  # Ex.: [[ "$m" == /mnt/media ]] && docker restart jellyfin
done
exit 0'

integracao_nas() {
  while true; do
    echo
    say "Integração com NAS: scripts seus que rodam toda vez que as pastas voltam" \
        "NAS integration: your own scripts that run every time the folders come back"
    say "  Pasta: $GUARD_HOOKS" "  Folder: $GUARD_HOOKS"
    local h n=0
    for h in "$GUARD_HOOKS"/*; do
      [[ -f "$h" && -x "$h" ]] || continue
      echo "    - $(basename "$h")"; n=$((n + 1))
    done
    (( n == 0 )) && say "    (nenhum script ainda)" "    (no script yet)"
    echo
    menu_select "$(t 'Criar um script a partir do modelo' 'Create a script from the template')" \
                "$(t 'Testar agora, com as pastas conectadas' 'Test now, with the connected folders')" \
                "$(t 'Voltar' 'Back')"
    case "$SELECTED_INDEX" in
      1)
        local nome=""
        read -rp "$(t 'Nome do script (ex.: 50-reiniciar-jellyfin): ' 'Script name (e.g. 50-restart-jellyfin): ')" nome || true
        nome="${nome//[^A-Za-z0-9._-]/-}"
        [[ -n "$nome" ]] || continue
        sudo mkdir -p "$GUARD_HOOKS"
        if sudo test -e "$GUARD_HOOKS/$nome"; then say "Já existe." "Already exists."; continue; fi
        printf '%s\n' "$MODELO_GANCHO" | sudo tee "$GUARD_HOOKS/$nome" > /dev/null
        sudo chmod 755 "$GUARD_HOOKS/$nome"
        say "Criado: $GUARD_HOOKS/$nome (edite com: sudo nano $GUARD_HOOKS/$nome)" \
            "Created: $GUARD_HOOKS/$nome (edit with: sudo nano $GUARD_HOOKS/$nome)"
        ;;
      2)
        coletar_montagens
        local ws=() i
        for i in "${!WHERES[@]}"; do findmnt -rn --mountpoint "${WHERES[$i]}" &>/dev/null && ws+=("${WHERES[$i]}"); done
        (( ${#ws[@]} > 0 )) || { say "Nenhuma pasta conectada agora." "No folder connected right now."; continue; }
        for h in "$GUARD_HOOKS"/*; do
          [[ -f "$h" && -x "$h" ]] || continue
          echo "==> $(basename "$h")"
          sudo timeout 300 "$h" "${ws[@]}" || say "    (terminou com erro)" "    (ended with an error)"
        done
        ;;
      *) return 0 ;;
    esac
  done
}

menu_avancado() {
  local primeira=1
  while true; do
    (( primeira == 1 )) || esperar_enter
    primeira=0
    TRILHA="$(t 'Avançado' 'Advanced')"
    if (( TELA_ALT == 1 )); then tela "$TRILHA"; else echo; fi
    say "Avançado (modo manual)" "Advanced (manual mode)"
    menu_select \
      "$(t 'Listar montagens (detalhes técnicos)' 'List mounts (technical details)')" \
      "$(t 'Criar uma montagem manualmente' 'Create a mount manually')" \
      "$(t 'Descobrir e adicionar, com todas as opções' 'Discover and add, with every option')" \
      "$(t 'Editar uma montagem' 'Edit a mount')" \
      "$(t 'Excluir montagens' 'Delete mounts')" \
      "$(t 'Integração com NAS' 'NAS integration')" \
      "$(t 'Guardião: instalar ou atualizar' 'Guard: install or update')" \
      "$(t 'Guardião: ver o registro' 'Guard: show the log')" \
      "$(t 'Ver as unidades geradas e as cópias de segurança' 'Show the generated units and backups')" \
      "$(t 'Comandos de linha equivalentes' 'Equivalent command-line options')" \
      "$(t 'Voltar' 'Back')"
    case "$SELECTED_INDEX" in
      1) listar_montagens ;;
      2) relatar_docker; mostrar_recomendacoes; criar_montagem ;;
      3) relatar_docker; mostrar_recomendacoes; criar_montagem_auto ;;
      4) editar_montagem ;;
      5) excluir_montagem ;;
      6) integracao_nas ;;
      7) echo; instalar_guardiao ;;
      8) echo; journalctl -u "$GUARD_NAME" -n 40 --no-pager 2>/dev/null || sudo journalctl -u "$GUARD_NAME" -n 40 --no-pager || true ;;
      9)
        coletar_montagens
        local f
        for f in ${UNIT_FILES[@]+"${UNIT_FILES[@]}"}; do echo; echo "==> $f"; cat "$f"; done
        echo
        echo "==> /etc/smb-wizard/backup"
        ls -1 /etc/smb-wizard/backup 2>/dev/null || say "    (nenhuma)" "    (none)"
        ;;
      10) echo; mostrar_ajuda ;;
      *) return 0 ;;
    esac
  done
}

VERSION="2.0.0"

# ── Tela alternativa / alternate screen ─────────────────────────────────────
#
# Como o less e o htop: o wizard roda na segunda tela do terminal, limpa a cada
# etapa (cabeçalho fixo e trilha de onde a pessoa está) e, ao sair, devolve o
# terminal exatamente como estava e imprime na tela normal o resumo do que foi
# feito, que fica no histórico e dá para copiar. Sem terminal de verdade, com
# TERM=dumb ou com --no-clear, a tela segue rolando como antes.
# Like less and htop: the wizard runs on the terminal's second screen, clears at
# each step (fixed header and a trail of where you are) and, on exit, gives the
# terminal back exactly as it was and prints a summary of what was done on the
# normal screen, where it stays in the scrollback. Without a real terminal, with
# TERM=dumb or with --no-clear, the screen keeps scrolling as before.

TELA_ALT=0
TRILHA=""
FEITO=()
AGRADECER=0

# anotar <linha>: entra no resumo impresso na saída
anotar() { FEITO+=("$1"); }

# tela <trilha>: tela limpa com o cabeçalho e a trilha
tela() {
  (( TELA_ALT == 1 )) || { [[ -n "${1:-}" ]] && secao_simples "$1"; return 0; }
  printf '\e[H\e[2J'
  cabecalho
  [[ -n "${1:-}" ]] && printf '  %s%s%s\n' "$C_D" "$1" "$C_0"
  echo
}

# secao_simples <título>: o título rolando, para quando não há tela alternativa
secao_simples() { local t0=$TELA_ALT; TELA_ALT=0; secao "$1"; TELA_ALT=$t0; }

# esperar_enter: antes de limpar, dá tempo de ler o resultado
esperar_enter() {
  (( TELA_ALT == 1 )) || return 0
  echo
  read -rp "$(msg press_enter)" _ || true
}

entrar_tela() {
  [[ -t 0 && -t 1 && "${TERM:-dumb}" != dumb && "${SEM_LIMPAR:-0}" != 1 ]] || return 0
  command -v tput &>/dev/null && tput smcup 2>/dev/null || return 0
  TELA_ALT=1
}

# sair_tela: roda sempre na saída (trap EXIT), inclusive com Ctrl+C ou erro
sair_tela() {
  local rc=$?
  tput cnorm 2>/dev/null || true
  if (( TELA_ALT == 1 )); then
    TELA_ALT=0
    tput rmcup 2>/dev/null || true
  fi
  if (( ${#FEITO[@]} > 0 )); then
    printf '%ssmb-wizard %s: %s%s\n' "$C_CIANO$C_B" "$VERSION" "$(t 'o que foi feito nesta sessão' 'what was done in this session')" "$C_0"
    printf '%s\n' "${FEITO[@]}"
    echo
  fi
  if (( rc != 0 && rc != 130 )); then
    linha_erro "$(t "O smb-wizard parou com erro (código $rc)${ERRO_ONDE:+ em: $ERRO_ONDE}." "smb-wizard stopped with an error (code $rc)${ERRO_ONDE:+ at: $ERRO_ONDE}.")"
  fi
  if (( AGRADECER == 1 )); then
    msg thanks_line1; echo
    msg thanks_line2; echo
    echo "https://github.com/rogercrocha/smb-wizard-for-linux"
  fi
}

# cabecalho: a caixa do topo, com o nome e a versão
cabecalho() {
  local sub larg=46 a b c d h v
  sub="$(t 'Pastas do NAS neste computador' 'NAS folders on this computer')"
  if [[ "$S_LINHA" == "─" ]]; then a="╭" b="╮" c="╰" d="╯" h="─" v="│"; else a="+" b="+" c="+" d="+" h="-" v="|"; fi
  local traco="" i
  for (( i = 0; i < larg; i++ )); do traco+="$h"; done
  printf '%s%s%s%s%s\n' "$C_CIANO" "$a" "$traco" "$b" "$C_0"
  printf '%s%s%s  %s%-*s%s%s%s%s\n' "$C_CIANO" "$v" "$C_0" "$C_B" $((larg - 2)) "smb-wizard $VERSION" "$C_0" "$C_CIANO" "$v" "$C_0"
  printf '%s%s%s  %s%*s%s%s%s\n' "$C_CIANO" "$v" "$C_0" "$sub" $((larg - 2 - ${#sub})) '' "$C_CIANO" "$v" "$C_0"
  printf '%s%s%s%s%s\n' "$C_CIANO" "$c" "$traco" "$d" "$C_0"
}

# --no-clear vale para o assistente: tira da lista antes das opções de linha.
# --no-clear applies to the wizard: take it out before the command-line options.
SEM_LIMPAR=0
_args=()
for _a in "$@"; do
  if [[ "$_a" == --no-clear ]]; then SEM_LIMPAR=1; else _args+=("$_a"); fi
done
set -- ${_args[@]+"${_args[@]}"}

if (( $# > 0 )); then
  CLI_GUARD=0; CLI_OWNER=""; CLI_REMOUNT=0; CLI_INSTALL=0
  while (( $# > 0 )); do
    case "$1" in
      --guard-all)     CLI_GUARD=1 ;;
      --install-guard) CLI_INSTALL=1 ;;
      --owner)         CLI_OWNER="${2:?--owner <usuario|todos>}"; shift ;;
      --remount)       CLI_REMOUNT=1 ;;
      -h|--help)       mostrar_ajuda; exit 0 ;;
      -V|--version)    echo "smb-wizard $VERSION"; exit 0 ;;
      *) echo "?? $1 (--help)"; exit 2 ;;
    esac
    shift
  done
  (( CLI_GUARD == 1 )) && { converter_todas_guardiao || exit 1; }
  (( CLI_INSTALL == 1 && CLI_GUARD == 0 )) && instalar_guardiao
  [[ -n "$CLI_OWNER" ]] && { echo; aplicar_dono_todas "$CLI_OWNER" || exit 1; }
  if (( CLI_REMOUNT == 1 )); then
    echo
    coletar_montagens
    remontar_montagens ${UNIT_FILES[@]+"${UNIT_FILES[@]}"}
  fi
  exit 0
fi

# A checagem roda uma vez só. Se algo faltava, pausa para a pessoa ler antes de
# o menu rolar a tela.
# The check runs once. If something was missing, pause so it can be read before
# the menu scrolls it away.
verificar_dependencias || { echo; read -rp "$(msg press_enter)" _; }

set -E
trap sair_tela EXIT
trap 'exit 130' INT TERM
trap 'ERRO_ONDE="${FUNCNAME[0]:-main}, $(t linha line) $LINENO"' ERR
entrar_tela

while true; do
  TRILHA=""
  if (( TELA_ALT == 1 )); then tela; else echo; cabecalho; echo; fi
  linha_estado
  echo
  say "O que você quer fazer?" "What would you like to do?"
  # A opção de atualizar só aparece quando há pasta antiga; as escolhas são
  # tratadas pelo nome, não pela posição.
  # The update option only shows when there is an old folder; choices are
  # handled by name, not by position.
  OP_ATUALIZAR="$(t "Atualizar as pastas antigas (${#ANTIGAS[@]})" "Update old folders (${#ANTIGAS[@]})")"
  opcoes=(
    "$(t 'Conectar pastas do NAS ou de outro computador' 'Connect folders from a NAS or another computer')"
    "$(t 'Ver minhas pastas conectadas' 'See my connected folders')"
    "$(t 'Mudar uma pasta conectada' 'Change a connected folder')"
    "$(t 'Desconectar pastas' 'Disconnect folders')"
    "$(t 'Verificar e consertar' 'Check and fix')"
  )
  (( ${#ANTIGAS[@]} > 0 )) && opcoes+=("$OP_ATUALIZAR")
  opcoes+=("$(t 'Avançado (modo manual)' 'Advanced (manual mode)')" "$(t 'Sair' 'Exit')")
  menu_select "${opcoes[@]}"
  escolha="$SELECTED_INDEX"
  if (( escolha > 5 )); then
    if [[ "$SELECTED_LABEL" == "$OP_ATUALIZAR" ]]; then escolha=8
    elif (( escolha == ${#opcoes[@]} )); then escolha=7
    else escolha=6; fi
  fi

  case "$escolha" in
    1) TRILHA="$(t 'Conectar' 'Connect')"; tela "$TRILHA"; assistente_conectar ;;
    2) TRILHA="$(t 'Minhas pastas' 'My folders')"; tela "$TRILHA"; ver_pastas ;;
    3) TRILHA="$(t 'Mudar' 'Change')"; tela "$TRILHA"; assistente_mudar ;;
    4) TRILHA="$(t 'Desconectar' 'Disconnect')"; tela "$TRILHA"; assistente_desconectar ;;
    5) TRILHA="$(t 'Verificar e consertar' 'Check and fix')"; tela "$TRILHA"; assistente_consertar ;;
    6) TRILHA="$(t 'Avançado' 'Advanced')"; menu_avancado; continue ;;
    7) AGRADECER=1; exit 0 ;;
    8) TRILHA="$(t 'Atualizar' 'Update')"; tela "$TRILHA"; assistente_atualizar ;;
    0) exit 0 ;;
  esac

  echo
  read -rp "$(msg press_enter)" _ || true
done
