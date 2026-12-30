#!/bin/sh
# Build a throw-away target tree for UserManager's self-test.
#   tests/make-sandbox.sh DIR
# All accounts are made up; nothing is copied from the real /etc.
set -e
D=${1:?usage: make-sandbox.sh DIR}
case "$D" in /tmp/*) ;; *) echo "refusing: $D is not below /tmp" >&2; exit 1;; esac
rm -rf "$D"
mkdir -p "$D/etc/default" "$D/etc/skel" "$D/etc/update-motd.d" "$D/home/carol" \
         "$D/var/mail" "$D/var/spool/cron/crontabs" "$D/usr/sbin" "$D/bin"
cd "$D/etc"
cat > passwd <<'EOF'
root:x:0:0:root:/root:/bin/bash
daemon:x:1:1:daemon:/usr/sbin:/usr/sbin/nologin
bin:x:2:2:bin:/bin:/usr/sbin/nologin
www-data:x:33:33:www-data:/var/www:/usr/sbin/nologin
nobody:x:65534:65534:nobody:/nonexistent:/usr/sbin/nologin
carol:x:1000:1000:Carol Example,Room 42,555-0100,555-0199,editor:/home/carol:/bin/bash
dave:x:1001:1001:Dave:/home/dave:/bin/sh
EOF
cat > shadow <<'EOF'
root:*:20000:0:99999:7:::
daemon:*:20000:0:99999:7:::
bin:*:20000:0:99999:7:::
www-data:*:20000:0:99999:7:::
nobody:*:20000:0:99999:7:::
carol:$y$j9T$abcdefghijklmnopqrstu.$abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNO:20100:0:99999:7:::
dave:!$y$j9T$abcdefghijklmnopqrstu.$abcdefghijklmnopqrstuvwxyzABCDEFGHIJKLMNO:20100:1:90:14:30:20500:
EOF
cat > group <<'EOF'
root:x:0:
daemon:x:1:
bin:x:2:
adm:x:4:carol
www-data:x:33:
sudo:x:27:carol
users:x:100:carol,dave
crontab:x:997:
nogroup:x:65534:
carol:x:1000:
dave:x:1001:
EOF
cat > gshadow <<'EOF'
root:*::
daemon:*::
bin:*::
adm:*::carol
www-data:*::
sudo:*::carol
users:*::carol,dave
crontab:!::
nogroup:*::
carol:!::
dave:!::
EOF
chmod 600 shadow gshadow
cat > login.defs <<'EOF'
# test login.defs
MAIL_DIR        /var/mail
HUSHLOGIN_FILE	.hushlogin
PASS_MAX_DAYS	99999
PASS_MIN_DAYS	0
PASS_WARN_AGE	7
UID_MIN			 1000
UID_MAX			60000
GID_MIN			 1000
GID_MAX			60000
LOGIN_RETRIES		5
ENCRYPT_METHOD YESCRYPT
USERGROUPS_ENAB yes
EOF
cat > shells <<'EOF'
# /etc/shells: valid login shells
/bin/sh
/bin/bash
EOF
cat > default/useradd <<'EOF'
SHELL=/bin/sh
EOF
printf 'Debian GNU/Linux 13 \\n \\l\n\n' > issue
printf 'Debian GNU/Linux 13\n' > issue.net
printf '\nWelcome to the sandbox.\n' > motd
printf '# /etc/ftpusers: users not allowed to log in by FTP\nroot\ndaemon\nbin\nnobody\n' > ftpusers
cat > services <<'EOF'
# Network services, Internet style
tcpmux		1/tcp				# TCP port service multiplexer
echo		7/tcp
echo		7/udp
ssh		22/tcp				# SSH Remote Login Protocol
smtp		25/tcp		mail
http		80/tcp		www		# WorldWideWeb HTTP
EOF
printf '#!/bin/sh\nuname -snrvm\n' > update-motd.d/10-uname
chmod 755 update-motd.d/10-uname
printf '# skel profile\n' > skel/.profile
printf 'Working on the sandbox.\n' > "$D/home/carol/.plan"
printf '# m h dom mon dow command\n0 3 * * * echo hi\n' > "$D/var/spool/cron/crontabs/carol"
chmod 600 "$D/var/spool/cron/crontabs/carol"
echo "sandbox ready: $D"
