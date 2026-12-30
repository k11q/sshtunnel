#!/bin/sh
# Everything that must pass before a commit. The tests with a real server need Docker, and are skipped
# without it.
set -eu
cd "$(dirname "$0")"

if docker info >/dev/null 2>&1; then
    keys=$(mktemp -d)
    trap 'docker stop "$server" >/dev/null; kill "$agent"; rm -r "$keys"' EXIT
    # Git does not keep the access rights that `ssh-add` wants.
    cp testdata/rsa "$keys" && chmod 600 "$keys/rsa"
    ssh-keygen -q -t ecdsa -N '' -f "$keys/unknown"
    ssh-agent -D -a "$keys/agent" >/dev/null 2>&1 &
    agent=$!
    until [ -S "$keys/agent" ]; do sleep 0.1; done
    SSH_AUTH_SOCK=$keys/agent ssh-add -q "$keys/unknown" "$keys/rsa"
    export SSHTUNNEL_TEST_AGENT="$keys/agent"

    server=$(docker run -d --rm -p 127.0.0.1::22 -p 127.0.0.1::23 -p 127.0.0.1::24 -p 127.0.0.1::25 -v "$PWD/testdata:/testdata:ro" alpine:3 sh -c '
        apk add -q openssh-server openssh-server-pam google-authenticator socat
        adduser -D me && echo me:secret | chpasswd 2>/dev/null
        mkdir -p ~me/.ssh /keys && cat /testdata/ed25519.pub /testdata/rsa.pub /testdata/locked_ecdsa.pub /testdata/locked_rsa.pub /testdata/pkcs1.pub > ~me/.ssh/authorized_keys
        cp /testdata/ed25519 /testdata/rsa /testdata/ecdsa /keys && chmod 600 /keys/*
        socat TCP-LISTEN:7,fork,reuseaddr EXEC:cat &
        socat UNIX-LISTEN:/tmp/echo.sock,fork,mode=777 EXEC:cat &
        socat -U TCP-LISTEN:8,fork,reuseaddr EXEC:"head -c 20000000 /dev/zero" &
        # Its emergency codes are easier than codes that change with the time.
        { printf "JBSWY3DPEHPK3PXP\n\" TOTP_AUTH\n"; yes 12345678 | head -n 200; } > ~me/.google_authenticator
        chown me ~me/.google_authenticator && chmod 600 ~me/.google_authenticator
        printf "account required pam_permit.so\nsession required pam_permit.so\nauth required pam_google_authenticator.so\n" > /etc/pam.d/code
        { echo "auth required pam_unix.so"; cat /etc/pam.d/code; } > /etc/pam.d/both
        extra() { /usr/sbin/sshd.pam -h /keys/ed25519 -o UsePAM=yes -o PerSourcePenalties=no "$@"; }
        extra -p 23 -o PAMServiceName=both -o PasswordAuthentication=no
        extra -p 24 -o PAMServiceName=code -o AuthenticationMethods=publickey,keyboard-interactive
        /usr/sbin/sshd -h /keys/ed25519 -p 25 -o PerSourcePenalties=no -o AuthenticationMethods=publickey,password
        exec /usr/sbin/sshd -D -e -h /keys/ed25519 -h /keys/ecdsa -h /keys/rsa \
            -o AllowTcpForwarding=yes -o RekeyLimit=4M -o MaxAuthTries=20 -o PerSourcePenalties=no')
    until docker logs "$server" 2>&1 | grep -q 'Server listening'; do sleep 0.3; done
    port() { docker port "$server" "$1/tcp" | sed 's/.*://'; }
    export SSHTUNNEL_TEST_PORT="$(port 22)" SSHTUNNEL_TEST_CODE_PORT="$(port 23)" SSHTUNNEL_TEST_KEY_CODE_PORT="$(port 24)" SSHTUNNEL_TEST_KEY_PASSWORD_PORT="$(port 25)"
else
    echo "Docker is not running, so the tests with a real server are skipped."
fi
# With a command, runs that instead: ./check.sh sh
if [ $# -gt 0 ]; then "$@"; exit; fi
blood check
blood lint
blood test
