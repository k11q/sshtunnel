Keys for tests only, made with `ssh-keygen`. Each `.sig` signs the text `hello` (`ssh-keygen -Y sign -n
file`), `fingerprints` lists the Ed25519, ECDSA and RSA keys, and `hashed` is a `known_hosts` file made
with `ssh-keygen -H`. The passphrase of `locked` is `secret`, and that of
the other locked ones `open sesame`. `pkcs1` and `pkcs8` are the same key, made with `openssl`.
