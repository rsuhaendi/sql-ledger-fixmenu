# Commit & Push dari Server Ini (SSH)

Untuk AI agent / operator berikutnya: repo ini di-push **via SSH deploy key**,
bukan token HTTPS. Remote sudah `git@github.com:rsuhaendi/sql-ledger-fixmenu.git`.

## Keadaan di server

- Key: `~/.ssh/id_ai` (ED25519, berpassphrase — hanya pemilik yang tahu).
- `~/.ssh/config` sudah mengarahkan `github.com` ke key itu
  (`IdentityFile ~/.ssh/id_ai`, `IdentitiesOnly yes`).
- Panduan lengkap pemilik: `/image/panduan-commit-repogit.txt`.

## Push lewat agent (passphrase tidak pernah lewat chat)

Pemilik server memuat key ke agent dengan socket tetap:

```bash
eval "$(ssh-agent -a /tmp/ssh-agent.sock)"
SSH_AUTH_SOCK=/tmp/ssh-agent.sock ssh-add ~/.ssh/id_ai
```

Lalu agent mana pun di server ini push dengan:

```bash
SSH_AUTH_SOCK=/tmp/ssh-agent.sock git push origin main
```

Cek dulu agent siap: `SSH_AUTH_SOCK=/tmp/ssh-agent.sock ssh-add -l`
harus menampilkan fingerprint
`SHA256:0d3GZcpIGvjPq9Fm9YzNKpDK1MCVtcFWpkJHKNql4Gw`.
Bila socket/agent mati (mis. habis reboot), minta pemilik menjalankan
dua perintah di atas lagi. **Jangan pernah meminta passphrase pemilik.**

## Alur commit

```bash
cd /sql-ledger
git status
git diff
git add <file-spesifik>     # JANGAN git add -A
git commit -m "pesan yang jelas"
SSH_AUTH_SOCK=/tmp/ssh-agent.sock git push origin main
```

Jangan ikutkan ke git: `users/*.conf`, `users/*.active`, `users/members`
(kecuali sengaja), file `*.bak-*`, `texput.log`, output spool/PDF.
Token PAT lama sudah tidak dipakai di remote mana pun — jangan buat
token baru yang ditempel ke URL; SSH deploy key repo ini cakupannya
hanya repo ini.
