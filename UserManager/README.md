# UserManager.app

User and group administration for GNUstep, in the spirit of
[xen0vas/UserManager](https://github.com/xen0vas/UserManager) (Qt), plus
editors for the login-related "special files" of a Debian system.

## Features

**Users** (main window, *Users* tab; double-click opens the panel)

* List with login, UID, primary group, full name, home, shell, status
  (active / locked / expired / password expired / must change / no
  password / nologin) and last login. Search field; system accounts can
  be hidden. Below the list is a finger-style summary of the selected user.
* *New User* / *Properties* panel:
  * **Account**: login name (rename, optionally renaming the private
    group too), UID, primary group or "create a group with the same
    name", the five GECOS fields (full name, room, work phone, home
    phone, other: chfn(1)/finger(1)), home directory (create it, copy
    from a skeleton directory, or move the contents), login shell, system
    account.
  * **Password**: keep / set / remove, hash method (system default from
    `ENCRYPT_METHOD`, yescrypt, gost-yescrypt, scrypt, bcrypt, SHA-512,
    SHA-256, MD5), strength meter (entropy, dictionary words, personal
    data), password and passphrase generator, lock account
    (`usermod -L`), force a change at next login (`chage -d 0`).
  * **Aging** (chage): minimum, maximum, warning and inactive days;
    account expiry date.
  * **Groups**: supplementary groups as a checklist.
  * **Access**: FTP login (`/etc/ftpusers`), crontab use
    (`cron.allow`/`cron.deny`, showing which policy is in effect), at/batch
    use (`at.allow`/`at.deny`), quiet login (`~/.hushlogin`), and the
    user's crontab as editable text.
  * **Finger**: `~/.plan`, `~/.project`, `~/.forward`, `~/.pgpkey`,
    `~/.nofinger`, with a finger preview.
  * **Info**: finger report, disk usage (`du`), quota, recent logins.
  * *Show Commands…* lists exactly what will run.
* Delete (optionally `userdel -r`, also removes the crontab and the name
  from ftpusers/cron/at lists), lock, unlock, expire password now.

**Groups**: list with members, "primary group of", administrators and
password state. The panel sets name, GID, members and gshadow
administrators (checkbox columns), and the group password (set / remove /
restrict, for newgrp(1) and sg(1)). Deleting a group that is still
someone's primary group is refused.

**Special Files** tab, with each man page's meaning summarised above the editor:

| File | Editor |
|------|--------|
| `/etc/nologin` (nologin(5)) | on/off switch plus the message |
| `/etc/issue` (issue(5), agetty) | text, insert-escape menu (`\n \l \S{…} \4 …`), live preview |
| `/etc/issue.net` | text, `%h %t %d …` escapes, preview |
| `/etc/motd` (motd(5)) | text, plus enable/disable of `/etc/update-motd.d` scripts |
| `/etc/login.defs` (login(1), login.defs(5)) | table of all known keys with explanations; edits keep the file's layout |
| `/etc/shells`, `/etc/securetty` | path lists |
| `/etc/ftpusers` (ftpusers(5)) | user checklist, "add all system accounts" |
| `/etc/cron.allow`, `/etc/cron.deny` (crontab(1)) | user checklist, file on/off, resulting policy |
| `/etc/at.allow`, `/etc/at.deny` | same for at(1) |
| `/etc/services` (services(5)) | searchable, editable table; untouched lines stay byte-identical |

Comments and the order of the remaining lines are kept in every list file.
crontab(1) calls the second file `cron.deny`; there is no `cron.disallow`.

**Logins** tab (login(1), last(1), who(1)): current sessions (from utmp,
or from `who -u` on Debian 13, which has no utmp file and asks logind) and
the login history (wtmpdb `last -j`, with a fallback text parser).

**Tools**: authenticate (load `/etc/shadow` and `/etc/gshadow`),
`pwck -r`/`grpck -r`, and a command log of everything run this session
(password data is never logged).

## How changes are made

UserManager never edits `/etc/passwd`, `/etc/shadow` or `/etc/group`
itself. Every change goes through the shadow tools (`useradd`, `usermod`,
`userdel`, `groupadd`, `groupmod`, `groupdel`, `gpasswd`, `chage`,
`chpasswd -e`, `chgpasswd -e`), which handle locking, nscd and the backup
files. Passwords are hashed in the app (libxcrypt) and sent on stdin, never
on a command line. The exception is a group password in `--prefix` mode,
which needs `groupmod -p`.

The bundled `Resources/um-helper` (C, about 700 lines) is the only part
that runs as root. It executes one batch per OK/Save and:

* runs only whitelisted shadow tools;
* writes only the special files listed above (atomically, keeping mode
  and owner);
* writes `~/.plan` and the other dotfiles after switching to the user's
  UID (no symlink tricks);
* runs `chmod` only on `/etc/update-motd.d/*`;
* manages crontabs with `crontab -u`.

It is started:

| Mode | When |
|------|------|
| directly | UserManager runs as root |
| `sudo -S` | default otherwise. A GNUstep password panel asks once; the password is kept in memory until quit (Preferences can turn that off). NOPASSWD rules work too. |
| `pkexec` | needs a polkit authentication agent (many tiling compositors have none). `data/org.gnustep.usermanager.policy` gives it a proper message and `auth_admin_keep`. |
| `unshare -r` | for a target root other than `/` |

**Target root** (Preferences): `/` manages this system. Any other directory
(a mounted image, a chroot) is changed with the tools' `--prefix` option
(`gpasswd --root`). A tree you own can then be edited without root, inside
a user namespace.

## Building

    apt install gnustep-devel libcrypt-dev
    . /usr/share/GNUstep/Makefiles/GNUstep.sh
    make
    openapp ./UserManager.app

Runtime: `passwd` (shadow tools), `login`, `sudo` or `pkexec`. Optional:
`cron`, `at`, `quota`, `finger`, `wamerican` (passphrases and the
dictionary check). The icon is drawn in code (`UMIcon.m`); redraw it with
`make icons`.

## Testing

    make selftest=yes
    ./UserManager.app/UserManager -UMSelfTest YES      # from this directory

It runs 129 checks:

* the parsers (passwd/shadow/group/gshadow, login.defs, list files,
  services round trip, issue escapes, `last -j`, `last` text, `who -u`);
* hashing in all methods, the generator and the strength meter;
* command generation, including "no false changes" for unchanged accounts;
* the helper's whitelist refusals.

Then it drives the real panels and file editors end to end against a
throw-away tree made by `tests/make-sandbox.sh` (made-up accounts, below
`/tmp`). The shadow tools run with `--prefix` inside `unshare -r`, so the
real system is never touched. The test covers:

* user create, rename and delete;
* passwords, locking, aging and groups;
* ftpusers, cron and at lists, crontab, `.plan` and `.hushlogin`;
* group create, rename, members, admins and password;
* nologin, issue, motd with its scripts, ftpusers, cron.allow, shells,
  securetty, login.defs and services.

`-UMSelfTestKeep YES` keeps the sandbox; `-UMSelfTestStay YES` leaves the
window open. Without user namespaces (sysctl) only the offline part runs.

To try the GUI on a sandbox:

    tests/make-sandbox.sh /tmp/umsb
    ./UserManager.app/UserManager -UMRoot /tmp/umsb

In a user namespace the new users' UIDs are not mapped, so `userdel -r`
there reports "home not owned by user, not removing" (status 12). On a
real system that status also means "account removed, home kept". The
helper reports it as a message instead of a failure.

## Source layout

| File | Purpose |
|------|---------|
| `UMModel` | users, groups, shadow, login.defs; target root and paths |
| `UMCommands` | user/group specs → operations (useradd … and list-file writes) |
| `UMPrivilege` | operations, batch encoding, sudo/pkexec/unshare/direct runner |
| `helper/um-helper.c` | the privileged batch executor |
| `UMFiles` | special-file catalogue, list/login.defs/services editors, issue escapes |
| `UMSessions` | utmp/who, last (JSON/text), finger report and dotfiles |
| `UMCrypt` | libxcrypt hashing, generator, strength |
| `UMAppController` | main window, menus, preferences, command log |
| `UMUserPanel`, `UMGroupPanel`, `UMFilesView` | the panels and the Special Files tab |
| `UMUI`, `UMTask`, `UMIcon` | UI builders and dialogs, process runner, icon |
| `UMSelfTest` | the scripted test |

## GNUstep notes

* Do not name a class method `+load`; the runtime calls it at start-up
  without an autorelease pool.
* `NSTableView` asks its data source for rows while it is being built,
  before your own state exists.
* `dictionaryWithObjectsAndKeys:` stops at the first nil value, so
  controls that are absent in a mode silently cut the dictionary short.
* GNUstep's `NSAlert` has no accessory view; `UMAskString` is a small
  modal panel instead.
* `NSLevelIndicator` style is set on its cell.
