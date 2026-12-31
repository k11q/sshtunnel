# sshtunnel

SSH tunnels for [Blood](https://blood-lang.org), written in Blood, without C code or the `ssh`
program. It does what `ssh -L` does: a port on this computer leads to a server that only an SSH server
can reach.

Early development: the API will change. Tested with OpenSSH, on macOS with Blood 0.0.25.

**Neither this code nor Blood's cryptography has been audited, so do not use it for servers that
matter.**

## Install

Add this to `package.blood`, then run `blood pkg lock`.

```blood
deps: [
    Dep { name: "sshtunnel", source: .Git { url: "https://github.com/k11q/sshtunnel.git", tag: "v0.6.0" }, caps: [.Clock, .Env, .Fs, .Net, .Random, .Scheduler] }
]
```

## Use

```blood
/// Reaches the database at `10.0.0.5:5432` through `bastion.example`.
fn count_users() -> u64
    needs { std.sys.Net, std.sys.Unix, std.sys.Dns, std.sys.Env, std.sys.Fs, std.sys.Poll, std.sys.Clock, std.sys.Random, std.sys.Stdio, std.tasks.Tasks } fails { sshtunnel.Error } {
    let config = sshtunnel.Config.for_user("me", "bastion.example", 22, "10.0.0.5", 5432)?
    let done = sshtunnel.with(config) { port => ask_database("127.0.0.1", port) }?
    if done.problem is .Some(why) { std.sys.Stdio.eprintln(why) }
    done.value
}
```

- `with` opens a tunnel, runs your code in another task, and closes the tunnel afterwards. `problem`
  says what went wrong with the tunnel meanwhile.
- `open`, `Tunnel.run` and `Tunnel.stopper` do the same in steps, for a tunnel that stays open.
- `Config.through` goes through a tunnel that is open already, for a server behind another one: put one
  `with` inside the work of the other. Each server has to prove its own name.
- With `Config.key`, one tunnel leads to any number of servers, such as those of a cluster: `connect_to(port, key, "10.0.0.6", 5432, 10000)`
  gives a socket to one of them. Other programs on this computer cannot use the tunnel, because they do not know the key.
- A `to_host` that is a full path, such as `/run/postgresql/.s.PGSQL.5432`, is a Unix socket on the SSH server.
- With `Config.command`, each connection to the port runs a command on the SSH server instead, such as `cat file`, and
  gets what it prints. Any program on this computer can do that while the tunnel is open, so let the command ask for
  a secret first if that matters.
- `settings(user_config(home)?, "db")?` tells what `~/.ssh/config` says about the server `db`: its real
  name, user, port, keys, agent and the servers on the way. `jumps` reads such a list on its own.
- If the server asks for something else, such as a one-time code, `open` and `with` fail with `Error.Asks`. Ask the
  user, and try again with the answer in `Config.code`.
- `Config.for_user` uses the agent, `~/.ssh/id_ed25519` and `~/.ssh/known_hosts` of this person.
  Fill in a `Config` yourself for anything else.

If the other end uses TLS, check its certificate for the real server's name, not for `127.0.0.1`.

## Security

- A server that is not in `known_hosts`, or has another key there, is refused before anything secret is
  sent. The error has the key's fingerprint, and the line to add if the user accepts it. Nothing is ever
  added by itself.
- While a tunnel is open, every program on this computer can use its port, as with `ssh -L`.
- Only these are offered: `curve25519-sha256`, `aes256-gcm@openssh.com`, and server keys of the kinds
  Ed25519, ECDSA P-256 and RSA with SHA-2.

## Limits

- Logs in with an agent, a key file, a password, or one of these and a code. Key files can be Ed25519, ECDSA with P-256 or
  RSA, from `ssh-keygen` also with a passphrase (`aes256-ctr`), or RSA as an unencrypted PEM file. No certificates, and
  no other kinds of keys: add those to your agent.
- One question for each login, apart from the password.
- Of `~/.ssh/config`, `Match` is only followed for `all`, `ProxyCommand` is told but not run, and a file
  that a `Host` block includes counts for every server.
- Only tunnels and commands: no terminal, no file transfer, no exit codes, and no ports on the server's side.

## Test

```sh
./check.sh
```

This tests against a real OpenSSH server in Docker when Docker is running. The keys in `testdata/` are
only for these tests.
