# Truzt backups and recovery

## Keep-awake ping
Runs by itself (`ops/keepalive.yml` (copy it to `.github/workflows/`)). Nothing to set up.

## Nightly encrypted backup (one-time setup)
0. Copy `ops/backup.yml` and `ops/keepalive.yml` into `.github/workflows/` (GitHub web: Add file, Create new file, name it `.github/workflows/backup.yml`, paste, commit).
1. Create a **private** repo named `truzt-backups` (empty, add a README so it has a main branch).
2. Create a fine-grained GitHub token for **only** `truzt-backups` with **Contents: Read and write**.
3. In Supabase, click **Connect**, choose **Session pooler**, and copy the URI (replace `[YOUR-PASSWORD]` with the database password).
4. In this repo go to Settings, Secrets and variables, Actions, and add three secrets:
   - `DB_URL`: the Session pooler URI
   - `BACKUP_PASSPHRASE`: a long phrase. **Keep a copy outside GitHub. Without it the backups can't be opened.**
   - `BACKUP_REPO_TOKEN`: the token from step 2
5. Open the Actions tab, choose "Nightly encrypted backup", and press **Run workflow** once to test it.

The last 30 nights are kept in `truzt-backups/nightly/`.

## Restoring
```
gpg --decrypt truzt-YYYY-MM-DD.sql.gz.gpg | gunzip > restore.sql
psql "$NEW_DB_URL" -f restore.sql
```
Restore into a fresh Supabase project, then point `config.js` at it. Practice this once so you know it works.
