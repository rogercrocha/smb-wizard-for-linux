# smb-wizard

[![release](https://img.shields.io/github/v/release/rogercrocha/smb-wizard-for-linux)](https://github.com/rogercrocha/smb-wizard-for-linux/releases)
[![license](https://img.shields.io/github/license/rogercrocha/smb-wizard-for-linux)](LICENSE)
![language](https://img.shields.io/github/languages/top/rogercrocha/smb-wizard-for-linux)

Interactive SMB mount manager for Linux via systemd `.mount` units.
Gerenciador interativo de montagens SMB para Linux via unidades `.mount` do systemd.

---

## English

Bilingual (English / Portuguese) wizard that connects folders from a NAS or another computer to a Linux machine, as systemd `.mount` units. It asks only what a non-technical person can answer and picks the recommended setup for the rest; every technical option is still there, under *Advanced*.

### Features

- A real wizard: finds the NAS on the network, checks the password, lets you tick the folders, asks who may open them and whether Docker uses them, and explains the plan in plain sentences before writing anything. See [Usage](#usage).
- When it finds nothing, it investigates why and says it in plain words, with the steps for the brand it recognises (Synology, QNAP, WD My Cloud, TrueNAS, Unraid, OpenMediaVault, Asustor, TerraMaster, UGREEN, Buffalo, Netgear ReadyNAS, router USB storage, Windows, Mac). See [When the NAS is not found](#when-the-nas-is-not-found).
- *Check and fix* finds folders that are stuck, connected the old way or open to every user, and fixes them with one confirmation.
- Finds folders made by version 1.x (boot-blocking modes, `noperm`, wait services, a fixed SMB version, an IP when the NAS has a name) and offers to update them: guard or on demand, an owner, the name and the negotiated version only after a test mount works, with a backup in `/etc/smb-wizard/backup`. Every unit now opens with two comment lines, `# Mount made by https://github.com/rogercrocha/smb-wizard-for-linux` and `# Ver.: x.x.x`, so the wizard knows for sure which version wrote it; units marked 2.0 or later are never treated as old, even with a wait mode or a fixed SMB version chosen under *Advanced*.
- On demand mode for laptops and the Steam Deck: the folder connects only when it is opened and lets go after 10 idle minutes, so nothing hangs away from home. See [On demand](#on-demand-laptops-and-the-steam-deck).
- When a folder connects but opens empty, it asks the NAS what it shows there for the same user and explains the likely cause (no read permission, wrong folder, a stale connection) instead of just saying "success". See [A folder opens empty](#a-folder-opens-empty).
- Old devices that only speak SMB 1.0 are detected and connected after a clear security warning; when a mount is refused over the protocol version, the wizard tries 3.1.1, 3.0, 2.1, 2.0 and 1.0 and keeps the first that works. See [Old SMB 1.0 devices](#old-smb-10-devices).
- Terminal only, on purpose: no GUI toolkit, so it runs the same on any distribution, over SSH and in the Steam Deck's console. Colours and symbols make it easy to read, and turn off on their own with `NO_COLOR`, outside a terminal or without a UTF-8 locale. Like `less` and `htop`, it runs on the terminal's alternate screen: each step starts on a clean screen with the header and a trail of where you are, and on exit your terminal is back exactly as it was, followed by a summary of what was done (folders, commands to check them, log path) that stays in the scrollback. `--no-clear` keeps the old scrolling output.

- Uses the server's name instead of its address whenever the name resolves, and explains in plain words what to reserve on the router when only an address is available. The manual flows under *Advanced* also print three short recommendations first. See [Addressing the server](#addressing-the-server).
- Checks its dependencies on startup, says what each one is for, and offers to install whatever is missing with the system's own package manager. See [Dependency check](#dependency-check).
- Detects the system language from `$LANG` and shows messages in Portuguese or English.
- Detects immutable systems (read-only `/`, e.g. Bazzite, Silverblue, SteamOS) and suggests `/home/<user>/mnt` instead of `/mnt` as the default mount base.
- Automatic mode: scans the local network for SMB servers, lists the shares a given login can see, and mounts several of them in one pass. See [Automatic mode](#automatic-mode).
- Arrow-key navigable menus (`↑` / `↓` + ENTER) with numeric shortcuts (digits 1–9) and ESC / `q` to cancel. Falls back to plain numbered input when stdin is not a TTY.
- Generates one systemd `.mount` unit per mount, with credentials stored in a separate `/etc/samba-cred-*.cred` file (mode 0600, owned by root). Credential filenames include the mountpoint, so two different mounts to the same `//server/share` do not collide.
- Pre-flight authentication check with `smbclient` before writing any files. Distinguishes bad credentials, unreachable host and non-existent share with distinct error messages.
- Auth retry loop with attempt counter (3 attempts) to avoid server-side account lockout.
- Automatic rollback if `systemctl enable --now` fails after files were already written.
- Guard mode (recommended): boot never waits for the share, and a timer mounts it as soon as the server answers, remounts it if it gets stuck and brings dependent services back. See [Guard mode](#guard-mode).
- Selectable boot behaviour: guard mode, let boot continue while the share mounts in the background, or hold the boot until the remote server answers. See [Boot behaviour](#boot-behaviour).
- Per-user permissions: each mount belongs to one local user (`uid`/`gid`, 0660/0770) instead of being open to every process through `noperm`. See [Permissions](#permissions).
- NAS integration: your own scripts in `/etc/smb-wizard/after-mount.d/` run every time shares come back. See [NAS integration](#nas-integration).
- Command line for whole-machine changes: `--guard-all`, `--owner`, `--remount`, `--install-guard`. See [Command line](#command-line).
- Optionally waits for the server's SMB port to answer before mounting, so a NAS that boots slower than the client does not leave the mount failed. See [Waiting for a slow server](#waiting-for-a-slow-server).
- Detects Docker and condenses the whole dependency question into one: does a container use these folders? See [Containers and the mount](#containers-and-the-mount).
- Optionally makes other services (Docker, Home Assistant, …) start only after the share is mounted, via a `RequiresMountsFor` drop-in.
- Change a connected folder in plain terms (the NAS's password changed, who may open it, which programs need it, the NAS's address changed), or edit every technical option under *Advanced*. Changes that need a remount stop the dependent services first and start them again afterwards, so Docker is never left down.
- Cleanup option that removes one or all mounts, with their units, credential files and empty mountpoint directories.

### Dependencies

- `bash` 4+
- `systemd`, `findmnt`, `mount.cifs` (package `cifs-utils`)
- `smbclient` (package `smbclient` on Debian / Raspberry Pi OS, `samba-client` on Fedora / RHEL) for the pre-flight check; the wizard works without it but skips the check, which is what catches a wrong server, share or password before anything is written
- `ncurses` (`tput`) for arrow-key menus
- `sudo` rights — the wizard calls `sudo` internally for privileged operations

You do not have to install these by hand — see below.

### Dependency check

On startup, before the menu, the wizard checks everything it needs and prints a
line per item saying what it is for:

```
==> Checking dependencies...

    ok                 mount.cifs       mounting SMB shares (essential)
    ok                 systemctl        generating and controlling the units (essential)
    ok                 systemd-escape   generating and controlling the units (essential)
    missing (optional) smbclient        testing access and listing shares (automatic mode)
    ok                 ip               scanning the network in automatic mode
    ok                 tput             arrow-key navigable menus
    missing (optional) nmblookup        showing server names during the scan

WARNING: dependencies are missing: smbclient nmblookup

Command that will be run:

    sudo apt-get install -y smbclient samba-common-bin

Install them now? [Y/n]
```

The package manager is detected (`apt-get`, `dnf`, `yum`, `pacman`, `zypper`,
`apk`, `rpm-ostree`) and package names are mapped per distribution family, so
`smbclient` resolves to `smbclient` on Debian and `samba-client` on Fedora or
SUSE. Commands that ship in the same package are collapsed into one entry. The
exact command is printed before it runs, and nothing is installed without a yes.
On apt systems the package list is refreshed first, since a stale cache is the
usual cause of a 404 on install.

On an immutable system (`rpm-ostree`), the wizard says up front that the change
only takes effect after a reboot rather than pretending the install was live.
If the package manager is not recognised, it lists the missing commands and
leaves the installation to you.

After installing it re-checks, so a package that did not actually provide the
command is reported rather than assumed. Declining is fine: only `mount.cifs`
and systemd are essential, and without them the wizard still lists, edits and
deletes existing mounts — it just says so instead of failing later.

### Addressing the server

You do not need the NAS's IP address. A name works as well, and usually better,
because it keeps working when the router hands out a new address:

```
nas.local          # mDNS name most NAS devices announce (Synology: <name>.local)
diskstation.local
192.168.1.20       # also fine, but reserve it on the router
```

When the wizard finds the NAS by scanning, it shows the name next to the
address and uses the name whenever it resolves. If you type a name that does
not resolve, *When the NAS is not found* says why and offers the address
instead.

The manual flows under *Advanced* start by printing three recommendations — reserve the server's IP or mount by name,
prefer share names without spaces or accents, and use a waiting boot mode when
the server boots slower than this machine.

The first one is the one that silently breaks a working setup: a mount pinned to
a DHCP address keeps working until the lease changes, and then fails at boot
with nothing obviously wrong. So whenever the server you typed or picked is an
IPv4 literal, the wizard says so on the spot and suggests reserving it on the
router.

In automatic mode it can do better than warn. The scan yields addresses, but it
also tries to name each one, and **how** the name was resolved decides what the
wizard does with it:

- **Resolved through `getent hosts`** (DNS, mDNS, `/etc/hosts`) — the wizard
  offers to mount by that name instead of the address. This is safe because
  `getent` and bash's `/dev/tcp` go through the same resolver, so a name
  `getent` resolved is a name the boot-time server-wait service can resolve too.
- **Resolved only by `nmblookup`** (NetBIOS) — the name is shown as a label and
  the address is kept, with a note saying why. systemd and `/dev/tcp` do not do
  NetBIOS, so mounting by such a name would leave the wait service polling a
  name it can never resolve.

The recommendation about share names is about your own convenience later, not a
limitation: shares with spaces and accents mount fine, and the wizard derives a
sanitised local path for them (`Video HD` becomes `video-hd`). But the local path
then differs from the share name, and spaces are awkward in `docker-compose`
volume lines and need `\040` in `fstab`.

### Quick install (one-liner)

Run the script directly from GitHub, no cloning needed:

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/rogercrocha/smb-wizard-for-linux/v2.0.0/smb-wizard.sh)
```

`bash <(curl ...)` (process substitution) is used instead of `curl ... | bash` so the interactive prompts and the arrow-key menu still work — the pipe form would consume stdin and break input. If you prefer to review the source before running it, use the clone-based installation below.

The wizard writes real units under `/etc/systemd/system`. *Delete a mount*
removes everything it created. Automatic mode needs `smbclient`, which the
startup check offers to install.

### Installation

```bash
git clone https://github.com/rogercrocha/smb-wizard-for-linux.git
cd smb-wizard-for-linux
chmod +x smb-wizard.sh
```

### Usage

```bash
sudo bash smb-wizard.sh
```

The home screen shows the state of your network folders in one line and asks
what you want to do:

1. **Connect folders from a NAS or another computer** — the wizard:
   1. looks for NAS devices and computers on the network and shows each one by
      name and brand;
   2. checks first which folders are open to guests, tests whether a guest can
      read them and write to them (creating and removing a hidden test folder),
      and offers to connect those first, with no password;
   3. asks for the NAS's user name and password and checks them right away,
      saying in plain words whether the password, the server or the folder was
      wrong;
   4. lists the folders that login can see, to tick;
   5. says where they will show up (`/mnt/<name>`, or your home folder on
      immutable systems), and offers to move aside any local files already in
      that place;
   6. asks who may open the files (only you, another user, or everyone);
   7. if Docker is installed, asks whether a container uses these folders;
   8. explains the plan in sentences, with the technical details one key away,
      and connects, showing how many items each folder has.

   It always uses [guard mode](#guard-mode) and lets the client and the NAS
   agree on the SMB version.
2. **See my connected folders** — where each one shows up, whether it is
   connected or waiting for the NAS, who may open it and which programs wait
   for it.
3. **Change a connected folder** — the NAS's password changed, who may open the
   files, programs that need the folder, the NAS's address or name changed, or
   the technical options.
4. **Disconnect folders** — one or several; the files stay on the NAS.
5. **Check and fix** — finds folders that are stuck or not connected while the
   NAS is up, mounts done the old way (which hold up boot), mounts open to every
   user, and stopped services that depend on them, then fixes everything with
   one confirmation.
6. **Advanced (manual mode)** — every technical option: list with technical
   details, create a mount by hand (domain, SMB version, the four boot modes,
   timeouts), discover and add with every option, edit, delete,
   [NAS integration](#nas-integration) scripts, install or update the guard and
   read its log, show the generated units and backups, and the equivalent
   command-line options.

### When the NAS is not found

If the search finds nothing (or yours is not on the list), the wizard looks into
why before saying anything. It checks whether this computer is on a network at
all, probes the devices that answered during the search on the usual ports,
reads what devices announce on the network (mDNS, when `avahi-browse` is
installed) and tries to recognise each one's brand from that, from its admin
page and from its network card's maker. Then it shows the likely cause first:

- a NAS whose SMB service is off, with where to turn it on for that brand;
- a NAS that refuses this computer: SMB off, auto block after wrong passwords,
  or a firewall, with where the block list lives for that brand;
- a device that only speaks SMB1;
- a device that announces shared folders but cannot be reached;
- a network larger than the part that was searched;
- if nothing answered at all: the NAS is off or still starting, this computer is
  on another network (guest Wi-Fi, another router, VPN), or the Wi-Fi keeps
  devices apart; plus what to check on Windows and on a Mac.

Then it offers to wait for the NAS (it searches every 10 seconds for up to 15
minutes and carries on by itself), search again more slowly, type the name or
address, or explain how to find the NAS's address for your brand. A typed
address that fails gets the same treatment: unknown name (try `.local`), no
answer, SMB off, or this computer refused.

### Command line

For changes that apply to every SMB mount on the machine at once:

```bash
sudo ./smb-wizard.sh --guard-all                # every SMB mount in guard mode, without unmounting
sudo ./smb-wizard.sh --owner <user|all>         # who may use the files (applies on the next mount)
sudo ./smb-wizard.sh --remount                  # remount all, stopping and restarting dependent services
sudo ./smb-wizard.sh --install-guard            # install or update the guard
sudo ./smb-wizard.sh --version
sudo ./smb-wizard.sh --help
```

They combine, in that order. A typical upgrade from an older version:

```bash
sudo ./smb-wizard.sh --guard-all --owner "$USER" --remount
```

### Automatic mode

*Advanced* → *Discover and add, with every option* is the technical version of
the wizard. Instead of typing a server and one share at a time, it works
backwards from the network:

1. **Scan.** The local `/24` is probed on port 445. The probe is bash's own
   `/dev/tcp`, 48 addresses at a time, so no `nmap` or other scanner is needed;
   a full sweep takes a few seconds. Responding addresses get a name from
   reverse DNS, or from `nmblookup` when it is installed. Networks wider than
   `/24` are not swept whole — only the range around your own address — and
   there is always a *Type the address manually* entry for a server the scan
   cannot see.
2. **Log in once.** Username, password and domain are asked a single time. The
   share listing doubles as the credential check, so a wrong password is caught
   here, with the usual three attempts before the wizard gives up to avoid
   locking the account.
3. **Pick the shares.** Everything the login can see is offered in the same
   checkbox menu used elsewhere — SPACE toggles, ENTER confirms. Printers,
   `IPC$` and administrative shares ending in `$` are filtered out.
4. **Answer the common questions once.** A base directory, the SMB version and
   the whole boot behaviour section (mode, timeouts, server wait, dependent
   services) are asked once and applied to every selected share.
5. **Review and go.** The summary lists each `//server/share -> /mount/point`
   pair before anything is written. Mount points are derived from the share
   name, lowercased, with anything awkward turned into `-` (`Video HD` becomes
   `video-hd`). Shares whose mount point already has a unit are marked
   `ALREADY EXISTS`, and you choose once whether to overwrite them or skip them.

Each mount still gets its own unit, its own credential file and its own
server-wait service, exactly as if it had been created one at a time — so
*Delete a mount* removes any one of them cleanly. Automatic mode needs
`smbclient`; without it the wizard says so and does nothing, since the whole
share listing is smbclient's job.

### Boot behaviour

When creating a mount (and from the *Edit a mount* menu, for mounts that already
exist) the wizard asks how boot should treat it. This is aimed at headless boxes —
a Raspberry Pi OS Lite running Home Assistant and other self-hosted apps, for
example — where services started at boot expect the share to already be there.

| Mode | Unit written | What happens at boot |
| --- | --- | --- |
| **Guard** (recommended) | `nofail` + `WantedBy=multi-user.target`, `echo_interval=10`, plus the `smb-wizard-guard.timer` | Boot never waits. A timer retries every 30 s until the server answers, remounts the share if it gets stuck after the server reboots, and brings dependent services back. See [Guard mode](#guard-mode). |
| **Do not wait** | `nofail` + `WantedBy=multi-user.target`, `TimeoutSec=30` | Boot never waits; the mount comes up in the background. Same behaviour as previous versions. |
| **Wait, but continue if it fails** | `nofail` + `Before=`/`WantedBy=remote-fs.target`, timeout you choose | Boot waits for the mount attempt to finish, up to the timeout. If the server is down, boot carries on normally. |
| **Wait and require success** | no `nofail` + `Before=`/`RequiredBy=remote-fs.target`, timeout you choose | Boot waits, and a failed mount fails `remote-fs.target`, so the system finishes booting in a `degraded` state. |
| **On demand** | `.mount` without `[Install]` + `.automount` with `TimeoutIdleSec=600`, `WantedBy=multi-user.target` | Nothing is mounted at boot. The share mounts the first time the folder is opened and lets go after 10 idle minutes. See [On demand](#on-demand-laptops-and-the-steam-deck). |

For the two waiting modes the wizard also:

- asks for the maximum time to wait (default 90 s, written as `TimeoutSec=`);
- checks that a wait-online service (`NetworkManager-wait-online.service`,
  `systemd-networkd-wait-online.service` or `ifupdown-wait-online.service`) is
  enabled, and offers to enable it. Without it `network-online.target` is
  reached immediately and the mount tends to fail at boot even though the unit
  declares `Requires=network-online.target`;
- makes sure `remote-fs.target` is enabled, since that is the target the mount
  is ordered before;
- optionally asks for services that must start only after the mount, and writes
  `/etc/systemd/system/<service>.d/10-smb-wizard-<mount>.conf` containing
  `RequiresMountsFor=<mount point>`. These drop-ins are removed together with the
  mount by the *Delete a mount* option. See [Picking dependent services](#picking-dependent-services).

Boot behaviour is shown for every mount in the listing, and switching a mount
between modes rewrites the unit and redoes the `systemctl enable` symlinks.

#### What happens when the mount fails

`mount.cifs` has no retry logic of its own. Against a server that is not up yet
it returns an error in **milliseconds** — connection refused, no route to host or
a name that does not resolve — so raising `TimeoutSec=` buys nothing at all: the
mount does not spend that time waiting, it fails immediately and stays failed.

Once the mount unit is `failed`, systemd does not retry it, and every service
with a `RequiresMountsFor` drop-in for that path refuses to start. In both
waiting modes that means the mount is down and Docker (or whatever depends on
it) stays down until someone intervenes. Mode 3 additionally leaves the system
`degraded`. That is what the option below is for.

### Guard mode

The guard is a small script, `/usr/local/sbin/smb-wizard-guard`, run by
`smb-wizard-guard.timer` 20 s after boot and then every 30 s. It only touches
`.mount` units that carry the line `# smb-wizard: guard` and are enabled. For
each of them:

- **Server down:** does nothing. If the share was mounted, the kernel CIFS
  client reconnects by itself when the server is back.
- **Not mounted, server answering on port 445:** starts the mount. A failed
  attempt backs off per server (30 s, 60 s, 120 s), and the other shares of that
  server wait for the next round, so a wrong password cannot trip the server's
  auto-block for repeated failed logins.
- **Mounted but not answering (`stat -f` times out) for two rounds in a row
  while the server answers:** lazy-unmounts (`umount -l`, which never hangs) and
  mounts again.
- **Dependent services** (the `RequiresMountsFor` drop-ins, typically
  `docker.service`): once every mount they depend on is back and answering, they
  are started if they were down, or restarted if they were running, because a
  container keeps the dead mount it was started with. This happens once per
  round, not once per share.
- **NAS integration:** every executable in `/etc/smb-wizard/after-mount.d/`
  runs as root after something was (re)mounted, with the mount points as
  arguments. See [NAS integration](#nas-integration).
- **Empty mount points are made immutable** (`chattr +i`), so while the share is
  away nothing can write into the local directory by mistake. *Delete a mount*
  removes the flag before `rmdir`.

Boot never waits on the share, so SSH logins and user services come up right
away. The guard logs to the journal: `journalctl -u smb-wizard-guard`.

To switch every existing SMB mount to guard mode at once, without unmounting
anything (the previous units are copied to `/etc/smb-wizard/backup/<date>/`):

```bash
sudo ./smb-wizard.sh --guard-all
```

`sudo ./smb-wizard.sh --install-guard` rewrites the guard script and units
(useful after updating the wizard).

### On demand (laptops and the Steam Deck)

The wizard asks whether this computer always stays on the NAS's network. If it
does not (a laptop, a Steam Deck), the folders are connected on demand: systemd
keeps an `.automount` watching the folder, and the share is mounted only when
something opens it. After 10 minutes without use it lets go. Away from home,
opening the folder just fails after a few seconds; boot, sleep and the file
manager never hang waiting for a NAS that is not there.

Switching an existing folder to on demand (*Change a connected folder* > *When
it connects*) unmounts it first, because systemd refuses to start an automount
over a path that is already mounted, and stops and restarts whatever depends on
it. Services that waited for the folder stop waiting, so they do not fail every
time the computer is away.

### A folder opens empty

When a folder connects but shows no files, the wizard does not just say
"success". It asks the NAS, with the same user, what it lists in that folder:

- the NAS refuses: that user has no read permission on the folder (on Synology,
  *Control Panel > Shared Folder > Edit > Permissions*);
- the NAS lists files: the connection is stale; *Check and fix* reconnects it;
- the NAS lists nothing too: the folder really is empty, or that user cannot
  see what is inside; check it is the right folder and its permissions.

### Old SMB 1.0 devices

Some old NAS boxes, routers with USB storage and media players only speak SMB
1.0, which today's Linux refuses by default. If listing the folders fails over
the protocol, the wizard tries again allowing 1.0; if a mount is refused over
the version (`error(95)` or `error(112)`), it tries 3.1.1, 3.0, 2.1, 2.0 and 1.0
on a temporary folder and keeps the first that works. It never does this after
a password error, so a wrong password is not repeated five times. SMB 1.0 is
used only after a warning (it was the way in for WannaCry) and your yes; turning
on SMB2 or SMB3 on the device is always the better fix.

### Permissions

Older versions mounted every share with `noperm`. With it the CIFS client checks
nothing: `file_mode` and `dir_mode` are only for show, and every process on the
machine, under any user, reads and writes the share with the mount's SMB
account.

New mounts ask who may use the files:

- **the user who ran sudo** (default): `uid`/`gid` of that user, `forceuid`,
  `forcegid`, `file_mode=0660`, `dir_mode=0770`, and the kernel enforces it.
  Root still gets through;
- **another user**, typed by name;
- **every user**: the old `noperm` behaviour, for machines where that is really
  wanted.

*Edit a mount* shows who owns each mount. To change it, use *Edit a mount* →
*Permissions*, or `--owner` for all mounts at once. The new options take effect
on the next mount; *Edit* remounts safely right away, and on the command line
add `--remount`.

### Safe remount

Restarting a `.mount` unit that has `RequiresMountsFor` dependents stops them
too, and they do not come back on their own: Docker stays down. Whenever the
wizard needs to remount (*Edit*, `--remount`), it instead:

1. stops the dependent services (and `docker.socket`, so nothing restarts them
   halfway);
2. unmounts with `umount -l`, which never hangs on a dead share or an open file;
3. mounts again;
4. starts the dependent services that were running;
5. runs the [NAS integration](#nas-integration) scripts.

### NAS integration

Executables in `/etc/smb-wizard/after-mount.d/` run as root every time shares
come back: when the guard mounts or remounts something, and at the end of a
safe remount. They receive the mount points that came back as arguments, run
in name order, and each one has 5 minutes. A failing script does not stop the
others. The guard creates the directory with a short README.

Use it for whatever on the machine depends on the NAS and does not notice by
itself that the share is back: reopen a browser tab or app that reads files
from it, restart a container that is not managed through `RequiresMountsFor`,
rescan a media library, send yourself a notification. Example,
`/etc/smb-wizard/after-mount.d/50-media-rescan`:

```bash
#!/bin/bash
# $@ = mount points that came back, e.g. /mnt/media
for m in "$@"; do
  [[ "$m" == /mnt/media ]] && docker restart jellyfin
done
exit 0
```

```bash
sudo chmod 755 /etc/smb-wizard/after-mount.d/50-media-rescan
```

The output goes to the guard's journal: `journalctl -u smb-wizard-guard`.

### Waiting for a slow server

Typical case: after a power cut, a Raspberry Pi finishes booting long before the
NAS it mounts from. When the two waiting boot modes are selected, the wizard
offers to generate a companion unit,
`/etc/systemd/system/smb-wizard-wait-<mount>.service`:

```ini
[Unit]
Description=Wait for SMB server nas.local before mounting /mnt/nas
Requires=network-online.target
After=network-online.target

[Service]
Type=oneshot
RemainAfterExit=yes
TimeoutStartSec=600
ExecStart=/bin/bash -c 'until timeout 3 bash -c "exec 3<>/dev/tcp/nas.local/445" 2>/dev/null; do sleep 5; done; sleep 3'
```

It polls the server's SMB port (445) every 5 seconds until it answers, then
waits 3 more seconds for the server to settle. The mount unit gains
`Requires=` and `After=` on it, so the mount is only attempted once the server
is actually reachable, and boot holds there in the meantime. The polling uses
bash's `/dev/tcp`, so nothing extra needs to be installed.

`TimeoutStartSec=` is the deadline you choose (default 600 s — 10 minutes). If the
server never shows up within it, the wait service fails, and `Requires=` makes
the mount give up rather than mount against a server known not to answer — the
same failed state as before, but only after a real deadline instead of after a
few milliseconds.

Ten minutes is the default because the scenario this targets is a general power
cut, where the whole chain comes back at once: the modem and router have to
finish before DNS resolves at all, and the server itself is doing a *dirty*
boot — filesystem checks, RAID consistency verification — which can take several
times longer than a clean one. Size the deadline against that, not against a
normal restart.

Waiting that long is more expensive than it looks. What the wait holds back is
`remote-fs.target` and everything ordered after it, and on Debian, Raspberry Pi
OS and most systemd distributions that includes `systemd-user-sessions.service`:
until it finishes, `/run/nologin` keeps non-root users from logging in (SSH
included), and user services started through lingering (`user@.service`) do not
run. Check on your system with
`systemctl show systemd-user-sessions -p After | tr ' ' '\n' | grep -c remote-fs`
(`1` means it waits). That is why the waiting modes are no longer the
recommendation: prefer [Guard mode](#guard-mode).

The wait loop is also what makes a slow modem harmless. It retries through name
resolution failures, so a hostname that does not resolve yet simply fails one
probe and is tried again 5 seconds later, until the router is back and answering
DNS.

The wait service is removed together with the mount by *Delete a mount*, and can
be added to or removed from an existing mount through *Edit a mount* → *Boot
behaviour*.

### Picking dependent services

The wizard scans the machine for services that plausibly consume a network
share and offers the ones that actually exist, in a checkbox menu — **SPACE**
toggles, digits `1`–`9` toggle, **ENTER** confirms, **ESC** or `q` selects none.
Several can be picked at once:

```
Which services must start only after this mount?
(SPACE toggles, ENTER confirms, ESC selects none)

  > [x] 1) docker.service
    [ ] 2) jellyfin.service
    [x] 3) docker-compose@midia.service
    [ ] 4) Other — type names manually
```

It looks for the common container runtimes and media/home-automation services
(`docker`, `podman`, `jellyfin`, `plexmediaserver`, `emby-server`,
`home-assistant`, `hass`) plus live instances of the usual templates
(`docker-compose@*`, `compose@*`, `podman-compose@*`, `home-assistant@*`). Bare
templates such as `docker-compose@.service` are filtered out, since an
uninstantiated template cannot be started.

Picking **Other** adds a free-text field on top of whatever was checked, so any
unit the scan missed can still be named (several, separated by spaces). If the
scan finds nothing at all, that free-text field is offered directly instead of
the menu.

Prefer a narrow unit over a broad one where you have the choice: a drop-in on
`docker-compose@midia.service` orders just that project behind the mount, while
one on `docker.service` puts every container on this machine behind it.

### Containers and the mount

The manual flows under *Advanced* report whether a container runtime is installed:

```
==> Docker detected: docker.service
    Mounts can be ordered ahead of it; the wizard asks when creating one.
```

```
==> Docker not detected.
    With no Docker there is no container to order behind the mount. If you
    install it later, come back via Edit a mount -> Dependent services.
```

**Automatic mode** then condenses the whole dependency step into one question,
instead of the checkbox menu:

```
==> Containers and this mount

    If a container uses this mount as a bind mount from the host filesystem,
    it must start only after it — otherwise it comes up against an empty
    directory and the files look like they vanished inside it.

    In exchange, this comes to depend on the mount and will not start if it fails:
        docker.service

Does any container use this mount through the host filesystem? [y/N]
```

Answering yes puts the drop-in on `docker.service` and nothing else. That is
deliberately the broad unit: ordering `docker.service` behind the mount already
covers every compose project, because those order themselves after the daemon.
And ordering is not restarting — `RequiresMountsFor` only says *after* — so
aiming at the whole service costs nothing here. The default is **no**, because
the trade is real: with the drop-in in place, a mount that fails keeps Docker
from starting at all.

With no container runtime installed, automatic mode falls back to the full
checkbox menu, since something else on the machine may still consume the share.
**Manual mode always uses the full menu**, so a narrower target such as
`docker-compose@midia.service` is still one keystroke away.

The selection can be revisited later through *Edit a mount* → *Dependent
services*, without recreating the mount. The menu opens with the currently
configured services already checked, so confirming with ENTER changes nothing;
services configured earlier that the scan does not recognise are listed too, so
editing never silently drops them. The new selection replaces the old one — the
previous drop-ins are removed and the chosen ones written. Since this only
touches other units' drop-ins, the share is not remounted.

### License

MIT — see `LICENSE`.

---

## Português

Assistente bilíngue (português / inglês) que conecta pastas de um NAS ou de outro computador a uma máquina Linux, como unidades `.mount` do systemd. Ele só pergunta o que uma pessoa leiga sabe responder e escolhe o recomendado para o resto; todas as opções técnicas continuam lá, no *Avançado*.

### Características

- Um assistente de verdade: acha o NAS na rede, confere a senha, deixa marcar as pastas, pergunta quem pode abri-las e se o Docker as usa, e explica o plano em frases antes de gravar qualquer coisa. Veja [Uso](#uso).
- Quando não acha nada, investiga o motivo e explica em palavras simples, com o passo a passo da marca que reconhecer (Synology, QNAP, WD My Cloud, TrueNAS, Unraid, OpenMediaVault, Asustor, TerraMaster, UGREEN, Buffalo, Netgear ReadyNAS, HD na USB do roteador, Windows, Mac). Veja [Quando o NAS não aparece](#quando-o-nas-não-aparece).
- *Verificar e consertar* acha pastas travadas, conectadas do jeito antigo ou abertas a todos os usuários, e conserta com uma confirmação só.
- Acha as pastas feitas pela versão 1.x (modos que seguram o boot, `noperm`, serviço de espera, versão do SMB fixa, IP quando o NAS tem nome) e oferece atualizá-las: guardião ou sob demanda, um dono, o nome e a versão negociada só depois de uma montagem de teste funcionar, com cópia em `/etc/smb-wizard/backup`. Toda unidade passa a abrir com duas linhas de comentário, `# Montagem feita pelo https://github.com/rogercrocha/smb-wizard-for-linux` e `# Ver.: x.x.x`, para o wizard saber com certeza qual versão a escreveu; unidades marcadas com 2.0 ou mais nunca são tratadas como antigas, mesmo com modo de espera ou versão do SMB fixa escolhidos no *Avançado*.
- Modo sob demanda para notebook e Steam Deck: a pasta conecta só quando é aberta e se solta depois de 10 minutos sem uso, então nada trava fora de casa. Veja [Sob demanda](#sob-demanda-notebook-e-steam-deck).
- Quando uma pasta conecta mas abre vazia, pergunta ao NAS o que ele mostra ali para o mesmo usuário e explica a causa provável (sem permissão de leitura, pasta errada, conexão velha), em vez de só dizer "sucesso". Veja [A pasta abre vazia](#a-pasta-abre-vazia).
- Aparelhos antigos que só falam SMB 1.0 são reconhecidos e conectados depois de um aviso de segurança claro; quando a montagem é recusada pela versão do protocolo, o wizard tenta 3.1.1, 3.0, 2.1, 2.0 e 1.0 e fica com a primeira que funcionar. Veja [Aparelhos antigos com SMB 1.0](#aparelhos-antigos-com-smb-10).
- Só terminal, de propósito: sem biblioteca gráfica, roda igual em qualquer distribuição, por SSH e no console do Steam Deck. Cores e símbolos facilitam a leitura e se desligam sozinhos com `NO_COLOR`, fora de um terminal ou sem locale UTF-8. Como o `less` e o `htop`, roda na tela alternativa do terminal: cada etapa começa numa tela limpa, com o cabeçalho e a trilha de onde você está, e ao sair o terminal volta exatamente como estava, seguido de um resumo do que foi feito (pastas, comandos para conferir, registro), que fica no histórico. `--no-clear` mantém a saída rolando como antes.

- Usa o nome do servidor em vez do endereço sempre que o nome resolve, e explica em palavras simples o que reservar no roteador quando só há o endereço. Os fluxos manuais do *Avançado* também mostram antes três recomendações curtas. Veja [Endereçando o servidor](#endereçando-o-servidor).
- Checa as dependências ao iniciar, diz para que serve cada uma e oferece instalar o que estiver faltando com o gerenciador de pacotes do próprio sistema. Veja [Checagem de dependências](#checagem-de-dependências).
- Detecta o idioma do sistema via `$LANG` e mostra mensagens em português ou inglês.
- Detecta sistemas imutáveis (`/` somente-leitura, ex: Bazzite, Silverblue, SteamOS) e sugere `/home/<usuário>/mnt` como base de montagem em vez de `/mnt`.
- Modo automático: varre a rede local atrás de servidores SMB, lista os compartilhamentos que um login consegue ver e monta vários de uma vez. Veja [Modo automático](#modo-automático).
- Menus navegáveis por setas (`↑` / `↓` + ENTER) com atalhos numéricos (dígitos 1–9) e ESC / `q` para cancelar. Cai em modo de entrada numerada quando stdin não é TTY.
- Gera uma unidade `.mount` por montagem com credenciais em arquivo separado em `/etc/samba-cred-*.cred` (modo 0600, dono root). O nome do arquivo de credencial inclui o ponto de montagem, então duas montagens distintas para `//servidor/share` não colidem.
- Checagem prévia de autenticação com `smbclient` antes de gravar qualquer arquivo. Distingue credenciais erradas, host inacessível e share inexistente.
- Loop de retentativa de autenticação com contador (3 tentativas) para evitar bloqueio de conta no servidor.
- Rollback automático se `systemctl enable --now` falhar depois que os arquivos já foram escritos.
- Modo guardião (recomendado): o boot nunca espera o compartilhamento, e um timer monta assim que o servidor responde, remonta se ele travar e religa os serviços dependentes. Veja [Modo guardião](#modo-guardião).
- Comportamento no boot selecionável: modo guardião, deixar o boot seguir enquanto o compartilhamento monta em segundo plano, ou segurar o boot até o servidor remoto responder. Veja [Comportamento no boot](#comportamento-no-boot).
- Permissões por usuário: cada montagem pertence a um usuário local (`uid`/`gid`, 0660/0770) em vez de ficar aberta a qualquer processo pelo `noperm`. Veja [Permissões](#permissões).
- Integração com NAS: seus próprios scripts em `/etc/smb-wizard/after-mount.d/` rodam toda vez que os compartilhamentos voltam. Veja [Integração com NAS](#integração-com-nas).
- Linha de comando para mudanças na máquina toda: `--guard-all`, `--owner`, `--remount`, `--install-guard`. Veja [Linha de comando](#linha-de-comando).
- Opcionalmente aguarda a porta SMB do servidor responder antes de montar, para que um NAS que liga mais devagar que o cliente não deixe a montagem falhada. Veja [Aguardando um servidor lento](#aguardando-um-servidor-lento).
- Detecta o Docker e resume a questão das dependências numa pergunta só: algum contêiner usa essas pastas? Veja [Contêineres e a montagem](#contêineres-e-a-montagem).
- Opcionalmente faz outros serviços (Docker, Home Assistant, …) iniciarem só depois que o compartilhamento estiver montado, via drop-in `RequiresMountsFor`.
- Mudar uma pasta conectada em termos simples (a senha do NAS mudou, quem pode abrir, quais programas precisam dela, o NAS mudou de endereço), ou editar todas as opções técnicas no *Avançado*. O que exige remontar para antes os serviços dependentes e os religa depois, então o Docker nunca fica parado.
- Limpeza removendo uma ou todas as montagens, com suas unidades, arquivos de credencial e diretórios vazios.

### Dependências

- `bash` 4+
- `systemd`, `findmnt`, `mount.cifs` (pacote `cifs-utils`)
- `smbclient` (pacote `smbclient` no Debian / Raspberry Pi OS, `samba-client` no Fedora / RHEL) para a checagem prévia; o script funciona sem ele mas pula a checagem, que é justamente o que pega servidor, compartilhamento ou senha errados antes de gravar qualquer coisa
- `ncurses` (`tput`) para os menus de seta
- Permissão de `sudo` — o script chama `sudo` internamente para operações privilegiadas

Não é preciso instalar isso na mão — veja abaixo.

### Checagem de dependências

Ao iniciar, antes do menu, o wizard confere tudo de que precisa e imprime uma
linha por item dizendo para que serve:

```
==> Verificando dependências...

    ok                 mount.cifs       montar compartilhamentos SMB (essencial)
    ok                 systemctl        gerar e controlar as unidades (essencial)
    ok                 systemd-escape   gerar e controlar as unidades (essencial)
    falta (opcional)   smbclient        testar o acesso e listar compartilhamentos (modo automático)
    ok                 ip               varrer a rede no modo automático
    ok                 tput             menus navegáveis por setas
    falta (opcional)   nmblookup        mostrar nomes dos servidores na varredura

AVISO: faltam dependências: smbclient nmblookup

Comando que será executado:

    sudo apt-get install -y smbclient samba-common-bin

Instalar agora? [Y/n]
```

O gerenciador de pacotes é detectado (`apt-get`, `dnf`, `yum`, `pacman`,
`zypper`, `apk`, `rpm-ostree`) e os nomes dos pacotes são mapeados por família
de distribuição, então `smbclient` resolve para `smbclient` no Debian e para
`samba-client` no Fedora ou no SUSE. Comandos que vêm do mesmo pacote são
reunidos numa entrada só. O comando exato é mostrado antes de rodar, e nada é
instalado sem um sim. Em sistemas apt a lista de pacotes é atualizada primeiro,
já que cache velho é a causa habitual de 404 na instalação.

Num sistema imutável (`rpm-ostree`), o wizard avisa de antemão que a mudança só
passa a valer depois de reiniciar, em vez de fingir que a instalação valeu na
hora. Se o gerenciador não for reconhecido, ele lista os comandos que faltam e
deixa a instalação para você.

Depois de instalar ele reconfere, então um pacote que não forneceu o comando
esperado é reportado em vez de presumido. Recusar não tem problema: só
`mount.cifs` e o systemd são essenciais, e sem eles o wizard ainda lista, edita
e exclui montagens existentes — ele apenas avisa, em vez de falhar mais adiante.

### Endereçando o servidor

Você não precisa do endereço IP do NAS. O nome funciona igual, e em geral
melhor, porque continua valendo quando o roteador dá um endereço novo:

```
nas.local          # nome mDNS que a maioria dos NAS anuncia (Synology: <nome>.local)
diskstation.local
192.168.1.20       # também serve, mas reserve o endereço no roteador
```

Quando acha o NAS pela busca na rede, o wizard mostra o nome ao lado do
endereço e usa o nome sempre que ele funciona. Se você digitar um nome que não
resolve, *Quando o NAS não aparece* explica o motivo e oferece o endereço.

Os fluxos manuais do *Avançado* começam mostrando três recomendações — reserve o IP do servidor ou
monte por nome, prefira nomes de compartilhamento sem espaços e sem acentos, e
use um modo de boot com espera quando o servidor liga mais devagar que esta
máquina.

A primeira é a que quebra em silêncio uma configuração que funcionava: uma
montagem fixada num endereço de DHCP segue funcionando até a concessão mudar, e
então falha no boot sem nada de obviamente errado. Por isso, sempre que o
servidor digitado ou escolhido é um literal IPv4, o wizard avisa ali mesmo e
sugere reservá-lo no roteador.

No modo automático ele consegue mais do que avisar. A varredura devolve
endereços, mas também tenta nomear cada um, e **como** o nome foi resolvido
decide o que o wizard faz com ele:

- **Resolvido pelo `getent hosts`** (DNS, mDNS, `/etc/hosts`) — o wizard oferece
  montar por esse nome em vez do endereço. Isso é seguro porque o `getent` e o
  `/dev/tcp` do bash passam pelo mesmo resolvedor, então um nome que o `getent`
  resolveu é um nome que o serviço de espera no boot também resolve.
- **Resolvido só pelo `nmblookup`** (NetBIOS) — o nome aparece como rótulo e o
  endereço é mantido, com uma nota explicando por quê. O systemd e o `/dev/tcp`
  não falam NetBIOS, então montar por um nome assim deixaria o serviço de espera
  sondando um nome que ele nunca resolve.

A recomendação sobre nomes de compartilhamento é pela sua conveniência depois,
não uma limitação: shares com espaços e acentos montam bem, e o wizard deriva um
caminho local saneado para eles (`Video HD` fica `video-hd`). Mas aí o caminho
local fica diferente do nome do share, e espaços atrapalham nas linhas de volume
do `docker-compose` e exigem `\040` no `fstab`.

### Instalação rápida (linha única)

Rodar o script direto do GitHub, sem clonar:

```bash
bash <(curl -fsSL https://raw.githubusercontent.com/rogercrocha/smb-wizard-for-linux/v2.0.0/smb-wizard.sh)
```

Usamos `bash <(curl ...)` (process substitution) em vez de `curl ... | bash` para que os prompts interativos e o menu de setas continuem funcionando — a forma com pipe ocuparia o stdin e quebraria a entrada do usuário. Se preferir revisar o código antes de rodar, use a instalação por clone abaixo.

O wizard grava unidades reais em `/etc/systemd/system`. *Excluir uma
montagem* remove tudo o que ele criou. O modo automático precisa do
`smbclient`, que a checagem inicial oferece instalar.

### Instalação

```bash
git clone https://github.com/rogercrocha/smb-wizard-for-linux.git
cd smb-wizard-for-linux
chmod +x smb-wizard.sh
```

### Uso

```bash
sudo bash smb-wizard.sh
```

A tela inicial mostra numa linha a situação das suas pastas da rede e pergunta o
que você quer fazer:

1. **Conectar pastas do NAS ou de outro computador** — o assistente:
   1. procura NAS e computadores na rede e mostra cada um pelo nome e pela
      marca;
   2. confere antes quais pastas estão abertas a visitantes, testa se um
      visitante consegue ler e gravar nelas (criando e apagando uma pasta oculta
      de teste) e oferece conectá-las primeiro, sem senha;
   3. pede o usuário e a senha do NAS e confere na hora, dizendo em palavras
      simples se o erro foi a senha, o servidor ou a pasta;
   4. lista as pastas que esse login enxerga, para marcar;
   5. diz onde elas vão aparecer (`/mnt/<nome>`, ou a pasta pessoal em sistemas
      imutáveis) e oferece guardar à parte os arquivos locais que já estiverem
      nesse lugar;
   6. pergunta quem pode abrir os arquivos (só você, outro usuário ou todos);
   7. se o Docker estiver instalado, pergunta se algum contêiner usa essas
      pastas;
   8. explica o plano em frases, com os detalhes técnicos a uma tecla, e
      conecta, mostrando quantos itens cada pasta tem.

   Ele sempre usa o [modo guardião](#modo-guardião) e deixa o cliente e o NAS
   combinarem a versão do SMB.
2. **Ver minhas pastas conectadas** — onde cada uma aparece, se está conectada
   ou esperando o NAS, quem pode abrir e quais programas esperam por ela.
3. **Mudar uma pasta conectada** — a senha do NAS mudou, quem pode abrir os
   arquivos, programas que precisam da pasta, o NAS mudou de endereço ou de
   nome, ou as opções técnicas.
4. **Desconectar pastas** — uma ou várias; os arquivos continuam no NAS.
5. **Verificar e consertar** — acha pastas travadas ou desconectadas com o NAS
   no ar, montagens do jeito antigo (que seguram o boot), montagens abertas a
   todos os usuários e serviços dependentes parados, e conserta tudo com uma
   confirmação só.
6. **Avançado (modo manual)** — todas as opções técnicas: listagem com
   detalhes técnicos, criar uma montagem à mão (domínio, versão SMB, os quatro
   modos de boot, prazos), descobrir e adicionar com todas as opções, editar,
   excluir, scripts da [integração com NAS](#integração-com-nas), instalar ou
   atualizar o guardião e ler o registro dele, ver as unidades geradas e as
   cópias de segurança, e os comandos de linha equivalentes.

### Quando o NAS não aparece

Se a busca não acha nada (ou o seu não está na lista), o assistente investiga o
motivo antes de dizer qualquer coisa. Confere se este computador está numa rede,
sonda nas portas de costume os aparelhos que responderam durante a busca, lê o
que os aparelhos anunciam na rede (mDNS, quando o `avahi-browse` está instalado)
e tenta reconhecer a marca de cada um por isso, pela página do painel e pelo
fabricante da placa de rede. Depois mostra primeiro a causa provável:

- um NAS com o serviço SMB desligado, com onde ligá-lo naquela marca;
- um NAS que recusa este computador: SMB desligado, bloqueio automático depois
  de senhas erradas, ou firewall, com onde fica a lista de bloqueio naquela
  marca;
- um aparelho que só fala SMB1;
- um aparelho que anuncia pastas compartilhadas mas não responde;
- uma rede maior que o trecho procurado;
- se nada respondeu: o NAS está desligado ou ainda ligando, este computador
  está em outra rede (Wi-Fi de visitantes, outro roteador, VPN), ou o Wi-Fi
  isola os aparelhos; e o que conferir no Windows e no Mac.

Em seguida oferece esperar o NAS (procura a cada 10 segundos por até 15 minutos
e segue sozinho), procurar de novo com mais tempo, digitar o nome ou o endereço,
ou explicar como descobrir o endereço do NAS na sua marca. Um endereço digitado
que falha recebe o mesmo tratamento: nome desconhecido (tente `.local`), sem
resposta, SMB desligado, ou este computador recusado.

### Linha de comando

Para mudanças que valem para todas as montagens SMB da máquina de uma vez:

```bash
sudo ./smb-wizard.sh --guard-all                # todas no modo guardião, sem desmontar
sudo ./smb-wizard.sh --owner <usuario|todos>    # quem pode usar os arquivos (vale na próxima montagem)
sudo ./smb-wizard.sh --remount                  # remonta todas, parando e religando os dependentes
sudo ./smb-wizard.sh --install-guard            # instala ou atualiza o guardião
sudo ./smb-wizard.sh --version
sudo ./smb-wizard.sh --help
```

Elas se combinam, nessa ordem. Atualização típica de uma versão anterior:

```bash
sudo ./smb-wizard.sh --guard-all --owner "$USER" --remount
```

### Modo automático

*Avançado* → *Descobrir e adicionar, com todas as opções* é a versão técnica do
assistente. Em vez de digitar um servidor e um compartilhamento por vez, ela
parte da rede:

1. **Varredura.** A `/24` local é sondada na porta 445. A sondagem usa o
   `/dev/tcp` do próprio bash, 48 endereços por vez, então não precisa de `nmap`
   nem de outro scanner; uma passada completa leva poucos segundos. Os endereços
   que respondem recebem nome por DNS reverso, ou pelo `nmblookup` quando ele
   está instalado. Redes maiores que `/24` não são varridas por inteiro — só a
   faixa em torno do seu próprio endereço — e há sempre a entrada *Digitar o
   endereço manualmente* para um servidor que a varredura não enxerga.
2. **Login uma única vez.** Usuário, senha e domínio são pedidos uma só vez. A
   listagem dos compartilhamentos já serve de teste das credenciais, então senha
   errada é pega aqui, com as três tentativas de sempre antes de desistir, para
   não bloquear a conta no servidor.
3. **Escolha dos compartilhamentos.** Tudo que o login consegue ver é oferecido
   no mesmo menu de marcação usado no resto do script — ESPAÇO marca, ENTER
   confirma. Impressoras, `IPC$` e compartilhamentos administrativos terminados
   em `$` ficam de fora.
4. **As perguntas comuns, uma vez só.** Diretório base, versão SMB e toda a
   seção de comportamento no boot (modo, tempos limite, espera pelo servidor,
   serviços dependentes) são perguntados uma vez e aplicados a todos os
   compartilhamentos escolhidos.
5. **Conferir e seguir.** O resumo lista cada par `//servidor/share -> /ponto/de/montagem`
   antes de qualquer arquivo ser gravado. Os pontos de montagem saem do nome do
   compartilhamento, em minúsculas, com o que for problemático virando `-`
   (`Video HD` fica `video-hd`). Compartilhamentos cujo ponto de montagem já tem
   unidade aparecem marcados com `JÁ EXISTE`, e você decide uma vez se
   sobrescreve ou pula.

Cada montagem continua ganhando a sua própria unidade, o seu próprio arquivo de
credencial e o seu próprio serviço de espera, exatamente como se tivesse sido
criada uma a uma — então *Excluir uma montagem* remove qualquer uma delas sem
sobras. O modo automático precisa do `smbclient`; sem ele o wizard avisa e não
faz nada, já que toda a listagem de compartilhamentos é trabalho dele.

### Comportamento no boot

Ao criar uma montagem (e pelo menu *Editar uma montagem*, para montagens que já
existem) o wizard pergunta como o boot deve tratá-la. A ideia é atender máquinas
headless — um Raspberry Pi OS Lite rodando Home Assistant e outros aplicativos
self-hosted, por exemplo — onde os serviços iniciados no boot já esperam
encontrar o compartilhamento montado.

| Modo | Unidade gerada | O que acontece no boot |
| --- | --- | --- |
| **Guardião** (recomendado) | `nofail` + `WantedBy=multi-user.target`, `echo_interval=10`, mais o `smb-wizard-guard.timer` | O boot nunca espera. Um timer tenta de novo a cada 30 s até o servidor responder, remonta o compartilhamento se ele travar depois de o servidor reiniciar e religa os serviços dependentes. Veja [Modo guardião](#modo-guardião). |
| **Não esperar** | `nofail` + `WantedBy=multi-user.target`, `TimeoutSec=30` | O boot nunca espera; a montagem sobe em segundo plano. Mesmo comportamento das versões anteriores. |
| **Esperar, mas seguir se falhar** | `nofail` + `Before=`/`WantedBy=remote-fs.target`, tempo que você escolher | O boot aguarda a tentativa de montagem terminar, até o tempo limite. Se o servidor estiver fora do ar, o boot segue normalmente. |
| **Esperar e exigir sucesso** | sem `nofail` + `Before=`/`RequiredBy=remote-fs.target`, tempo que você escolher | O boot aguarda e, se a montagem falhar, o `remote-fs.target` falha junto: o sistema termina o boot em estado `degraded`. |
| **Sob demanda** | `.mount` sem `[Install]` + `.automount` com `TimeoutIdleSec=600`, `WantedBy=multi-user.target` | Nada é montado no boot. O compartilhamento monta na primeira vez que a pasta é aberta e se solta depois de 10 minutos sem uso. Veja [Sob demanda](#sob-demanda-notebook-e-steam-deck). |

Nos dois modos de espera o wizard também:

- pergunta o tempo máximo de espera (padrão 90 s, gravado como `TimeoutSec=`);
- verifica se há um serviço wait-online (`NetworkManager-wait-online.service`,
  `systemd-networkd-wait-online.service` ou `ifupdown-wait-online.service`)
  habilitado e oferece habilitá-lo. Sem ele o `network-online.target` é atingido
  de imediato e a montagem tende a falhar no boot, mesmo com a unidade
  declarando `Requires=network-online.target`;
- garante que o `remote-fs.target` esteja habilitado, já que é o target antes do
  qual a montagem é ordenada;
- opcionalmente pergunta quais serviços devem iniciar só depois da montagem e
  grava `/etc/systemd/system/<serviço>.d/10-smb-wizard-<montagem>.conf` com
  `RequiresMountsFor=<ponto de montagem>`. Esses drop-ins são removidos junto com
  a montagem pela opção *Excluir uma montagem*. Veja
  [Escolhendo os serviços dependentes](#escolhendo-os-serviços-dependentes).

O comportamento no boot é exibido para cada montagem na listagem, e trocar de
modo reescreve a unidade e refaz os symlinks do `systemctl enable`.

#### O que acontece quando a montagem falha

O `mount.cifs` não tem retentativa própria. Contra um servidor que ainda não
subiu ele retorna erro em **milissegundos** — conexão recusada, sem rota até o
host ou nome que não resolve — então aumentar o `TimeoutSec=` não adianta nada:
a montagem não passa esse tempo esperando, ela falha na hora e fica falhada.

Uma vez que a unidade de montagem está `failed`, o systemd não tenta de novo, e
todo serviço com drop-in `RequiresMountsFor` para aquele caminho se recusa a
iniciar. Nos dois modos de espera isso significa montagem fora do ar e Docker (ou
o que quer que dependa dela) parado até alguém intervir. O modo 3 ainda deixa o
sistema `degraded`. É exatamente para isso que serve a opção abaixo.

### Modo guardião

O guardião é um script pequeno, `/usr/local/sbin/smb-wizard-guard`, rodado pelo
`smb-wizard-guard.timer` 20 s depois do boot e depois a cada 30 s. Ele só mexe
em unidades `.mount` que têm a linha `# smb-wizard: guard` e estão habilitadas.
Para cada uma:

- **Servidor fora do ar:** não faz nada. Se o compartilhamento estava montado, o
  cliente CIFS do kernel reconecta sozinho quando o servidor volta.
- **Desmontado, servidor respondendo na porta 445:** monta. Uma tentativa que
  falha espera mais a cada vez, por servidor (30 s, 60 s, 120 s), e os outros
  compartilhamentos do mesmo servidor ficam para a rodada seguinte, para que uma
  senha errada não dispare o bloqueio automático do servidor por logins
  falhos.
- **Montado mas sem responder (`stat -f` estoura o tempo) por duas rodadas
  seguidas, com o servidor no ar:** desmonta com `umount -l` (que nunca trava) e
  monta de novo.
- **Serviços dependentes** (os drop-ins `RequiresMountsFor`, em geral o
  `docker.service`): quando todas as montagens de que dependem voltaram e
  respondem, são ligados se estavam parados, ou reiniciados se estavam rodando,
  porque um contêiner fica preso à montagem morta com que foi iniciado. Isso
  acontece uma vez por rodada, não uma vez por compartilhamento.
- **Integração com NAS:** todo executável em `/etc/smb-wizard/after-mount.d/`
  roda como root depois que algo foi (re)montado, com os pontos de montagem
  como argumentos. Veja [Integração com NAS](#integração-com-nas).
- **Pontos de montagem vazios ficam imutáveis** (`chattr +i`): com o
  compartilhamento fora, nada grava na pasta local por engano. *Excluir uma
  montagem* tira a marca antes do `rmdir`.

O boot nunca espera o compartilhamento, então o login por SSH e os serviços de
usuário sobem na hora. O guardião registra no journal:
`journalctl -u smb-wizard-guard`.

Para passar todas as montagens SMB existentes para o modo guardião de uma vez,
sem desmontar nada (as unidades anteriores são copiadas para
`/etc/smb-wizard/backup/<data>/`):

```bash
sudo ./smb-wizard.sh --guard-all
```

`sudo ./smb-wizard.sh --install-guard` regrava o script e as unidades do guardião
(útil depois de atualizar o wizard).

### Sob demanda (notebook e Steam Deck)

O wizard pergunta se este computador fica sempre na rede do NAS. Se não fica
(um notebook, um Steam Deck), as pastas são conectadas sob demanda: o systemd
mantém uma `.automount` vigiando a pasta, e o compartilhamento só é montado
quando alguém a abre. Depois de 10 minutos sem uso, ele se solta. Fora de casa,
abrir a pasta só dá erro depois de alguns segundos; o boot, a suspensão e o
gerenciador de arquivos nunca ficam travados esperando um NAS que não está lá.

Passar uma pasta que já existe para sob demanda (*Mudar uma pasta conectada* >
*Quando conecta*) desmonta a pasta antes, porque o systemd recusa ligar uma
automount sobre um caminho já montado, e para e religa o que depende dela. Os
serviços que esperavam pela pasta deixam de esperar, para não falharem toda vez
que o computador estiver fora.

### A pasta abre vazia

Quando uma pasta conecta mas não mostra arquivos, o wizard não diz só
"sucesso". Ele pergunta ao NAS, com o mesmo usuário, o que há naquela pasta:

- o NAS recusa: esse usuário não tem permissão de leitura nela (no Synology,
  *Painel de Controle > Pasta compartilhada > Editar > Permissões*);
- o NAS lista arquivos: a conexão ficou velha; *Verificar e consertar* reconecta;
- o NAS também não lista nada: a pasta está mesmo vazia, ou esse usuário não
  enxerga o que há dentro; confira se é a pasta certa e as permissões dela.

### Aparelhos antigos com SMB 1.0

Alguns NAS antigos, roteadores com HD na USB e media players só falam SMB 1.0,
que o Linux de hoje recusa por padrão. Se a listagem das pastas falhar pelo
protocolo, o wizard tenta de novo aceitando o 1.0; se a montagem for recusada
pela versão (`error(95)` ou `error(112)`), ele tenta 3.1.1, 3.0, 2.1, 2.0 e 1.0
numa pasta temporária e fica com a primeira que funcionar. Nunca faz isso
depois de erro de senha, para não repetir uma senha errada cinco vezes. O SMB
1.0 só é usado depois de um aviso (foi a porta do WannaCry) e do seu sim; ligar
o SMB2 ou SMB3 no aparelho é sempre a solução melhor.

### Permissões

As versões anteriores montavam tudo com `noperm`. Com ele o cliente CIFS não
confere nada: `file_mode` e `dir_mode` viram só aparência, e qualquer processo
da máquina, de qualquer usuário, lê e grava no compartilhamento com a conta SMB
da montagem.

As montagens novas perguntam quem pode usar os arquivos:

- **o usuário que rodou o sudo** (padrão): `uid`/`gid` dele, `forceuid`,
  `forcegid`, `file_mode=0660`, `dir_mode=0770`, e o kernel confere. O root
  continua passando;
- **outro usuário**, digitado pelo nome;
- **todos os usuários**: o comportamento antigo, com `noperm`, para máquinas em
  que isso é mesmo o desejado.

O *Editar uma montagem* mostra o dono de cada montagem. Para trocar, use
*Editar uma montagem* → *Permissões*, ou `--owner` para todas de uma vez. As opções novas
valem na próxima montagem; o *Editar* já remonta com segurança, e na linha de
comando acrescente `--remount`.

### Remontagem segura

Reiniciar uma unidade `.mount` que tem dependentes por `RequiresMountsFor` para
esses serviços junto, e eles não voltam sozinhos: o Docker fica parado. Sempre
que o wizard precisa remontar (*Editar*, `--remount`), ele:

1. para os serviços dependentes (e o `docker.socket`, para nada religá-los no
   meio do caminho);
2. desmonta com `umount -l`, que nunca trava com compartilhamento morto nem com
   arquivo aberto;
3. monta de novo;
4. religa os serviços dependentes que estavam rodando;
5. roda os scripts da [Integração com NAS](#integração-com-nas).

### Integração com NAS

Os executáveis em `/etc/smb-wizard/after-mount.d/` rodam como root toda vez que
compartilhamentos voltam: quando o guardião monta ou remonta algo e no fim de
uma remontagem segura. Recebem como argumentos os pontos de montagem que
voltaram, rodam em ordem de nome e cada um tem 5 minutos. Um script que falha
não impede os outros. O guardião cria a pasta com um README
curto.

Serve para o que na máquina depende do NAS e não percebe sozinho que o
compartilhamento voltou: reabrir uma aba do navegador ou um aplicativo que lê
arquivos dele, reiniciar um contêiner que não está ligado por
`RequiresMountsFor`, reindexar uma biblioteca de mídia, mandar uma notificação
para você. Exemplo, `/etc/smb-wizard/after-mount.d/50-media-rescan`:

```bash
#!/bin/bash
# $@ = pontos de montagem que voltaram, ex.: /mnt/media
for m in "$@"; do
  [[ "$m" == /mnt/media ]] && docker restart jellyfin
done
exit 0
```

```bash
sudo chmod 755 /etc/smb-wizard/after-mount.d/50-media-rescan
```

A saída vai para o journal do guardião: `journalctl -u smb-wizard-guard`.

### Aguardando um servidor lento

Caso típico: depois de uma queda de energia, um Raspberry Pi termina o boot muito
antes do NAS de onde ele monta. Quando um dos dois modos de espera é escolhido, o
wizard oferece gerar uma unidade acompanhante,
`/etc/systemd/system/smb-wizard-wait-<montagem>.service`:

```ini
[Unit]
Description=Wait for SMB server nas.local before mounting /mnt/nas
Requires=network-online.target
After=network-online.target

[Service]
Type=oneshot
RemainAfterExit=yes
TimeoutStartSec=600
ExecStart=/bin/bash -c 'until timeout 3 bash -c "exec 3<>/dev/tcp/nas.local/445" 2>/dev/null; do sleep 5; done; sleep 3'
```

Ela sonda a porta SMB do servidor (445) a cada 5 segundos até responder e então
espera mais 3 segundos para o servidor assentar. A unidade de montagem ganha
`Requires=` e `After=` sobre ela, de modo que a montagem só é tentada quando o
servidor está de fato acessível — e o boot fica segurando nesse ponto. A sondagem
usa o `/dev/tcp` do bash, então nada extra precisa ser instalado.

O `TimeoutStartSec=` é o prazo que você escolhe (padrão 600 s — 10 minutos). Se o
servidor não aparecer dentro dele, o serviço de espera falha, e o `Requires=` faz
a montagem desistir em vez de montar contra um servidor que sabidamente não
respondeu — o mesmo estado de falha de antes, mas só depois de um prazo real, e
não depois de alguns milissegundos.

Dez minutos é o padrão porque o cenário alvo é uma queda de energia geral, em que
a cadeia inteira volta junto: o modem e o roteador precisam terminar antes de o
DNS sequer resolver, e o servidor está fazendo um boot *sujo* — checagem de
sistema de arquivos, verificação de consistência do RAID — que pode levar várias
vezes o tempo de um boot limpo. Dimensione o prazo por esse pior caso, não por um
reinício normal.

Esperar tudo isso custa mais do que parece. O que a espera segura é o
`remote-fs.target` e tudo o que vem ordenado depois dele, e no Debian, no
Raspberry Pi OS e na maioria das distribuições com systemd isso inclui o
`systemd-user-sessions.service`: enquanto ele não termina, o `/run/nologin`
impede o login de usuários que não são root (inclusive por SSH), e os serviços de
usuário iniciados por linger (`user@.service`) não sobem. Confira no seu sistema
com `systemctl show systemd-user-sessions -p After | tr ' ' '\n' | grep -c remote-fs`
(`1` quer dizer que ele espera). Por isso os modos de espera deixaram de ser a
recomendação: prefira o [Modo guardião](#modo-guardião).

O loop de espera também é o que torna um modem lento inofensivo. Ele retenta
inclusive quando o nome não resolve, então um hostname ainda sem DNS apenas falha
uma sondagem e é tentado de novo 5 segundos depois, até o roteador voltar e
responder.

O serviço de espera é removido junto com a montagem pela opção *Excluir uma
montagem*, e pode ser adicionado ou retirado de uma montagem existente em
*Editar uma montagem* → *Comportamento no boot*.

### Escolhendo os serviços dependentes

O wizard varre a máquina atrás de serviços que plausivelmente consomem um
compartilhamento de rede e oferece os que existem de fato, num menu de marcação —
**ESPAÇO** marca/desmarca, os dígitos `1`–`9` também alternam, **ENTER** confirma
e **ESC** ou `q` não escolhe nenhum. Dá para marcar vários de uma vez:

```
Quais serviços devem iniciar só depois desta montagem?
(ESPAÇO marca/desmarca, ENTER confirma, ESC não escolhe nenhum)

  > [x] 1) docker.service
    [ ] 2) jellyfin.service
    [x] 3) docker-compose@midia.service
    [ ] 4) Outro — digitar nomes manualmente
```

Ele procura os runtimes de contêiner e serviços de mídia/automação mais comuns
(`docker`, `podman`, `jellyfin`, `plexmediaserver`, `emby-server`,
`home-assistant`, `hass`) e mais as instâncias vivas dos templates usuais
(`docker-compose@*`, `compose@*`, `podman-compose@*`, `home-assistant@*`).
Templates puros como `docker-compose@.service` ficam de fora, já que um template
sem instância não pode ser iniciado.

Marcar **Outro** abre um campo livre por cima do que já foi marcado, então
qualquer unidade que a varredura não pegou ainda pode ser informada (várias,
separadas por espaço). Se a varredura não achar nada, esse campo livre é
oferecido direto, no lugar do menu.

Prefira a unidade mais estreita quando tiver escolha: um drop-in em
`docker-compose@midia.service` ordena só aquele projeto atrás da montagem,
enquanto um em `docker.service` coloca todos os contêineres da máquina atrás
dela.

### Contêineres e a montagem

Os fluxos manuais do *Avançado* informam se há um runtime de contêiner instalado:

```
==> Docker detectado: docker.service
    As montagens podem ser ordenadas antes dele; o wizard pergunta na criação.
```

```
==> Docker não detectado.
    Sem Docker não há contêiner para ordenar atrás da montagem. Se instalar
    depois, volte em Editar uma montagem -> Serviços dependentes.
```

O **modo automático** então resume todo o passo de dependências numa pergunta
só, em vez do menu de marcação:

```
==> Contêineres e esta montagem

    Se algum contêiner usa esta montagem por bind mount do filesystem do host,
    ele precisa iniciar só depois dela — senão sobe contra um diretório vazio e
    os arquivos parecem ter desaparecido lá dentro.

    Em troca, isto passa a depender da montagem e não inicia se ela falhar:
        docker.service

Algum contêiner usa esta montagem pelo filesystem do host? [y/N]
```

Responder sim grava o drop-in no `docker.service` e em nada mais. A unidade
larga é escolha deliberada: ordenar o `docker.service` atrás da montagem já
cobre todos os projetos compose, porque eles se ordenam depois do daemon. E
ordenar não é reiniciar — o `RequiresMountsFor` só diz *depois de* — então mirar
o serviço inteiro aqui não custa nada. O padrão é **não**, porque a troca é
real: com o drop-in no lugar, uma montagem que falha impede o Docker de iniciar.

Sem runtime de contêiner instalado, o modo automático volta ao menu de marcação
completo, já que outra coisa na máquina ainda pode consumir o compartilhamento.
O **modo manual sempre usa o menu completo**, então um alvo mais estreito como
`docker-compose@midia.service` continua a uma tecla de distância.

A escolha pode ser revista depois em *Editar uma montagem* → *Serviços
dependentes*, sem precisar recriar a montagem. O menu abre com os serviços já
configurados marcados, então confirmar com ENTER não muda nada; serviços
configurados antes que a varredura não reconhece também aparecem na lista, de
modo que editar nunca os descarta em silêncio. A nova seleção substitui a
anterior — os drop-ins antigos são removidos e os escolhidos são gravados. Como
isso mexe apenas em drop-ins de outras unidades, o compartilhamento não é
remontado.

### Licença

MIT — veja `LICENSE`.
