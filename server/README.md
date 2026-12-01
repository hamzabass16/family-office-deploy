# The app on a small server, the model on the office's own computer

The cheapest setup that is always on: the app runs on a small rented Linux server (a Hetzner
Cloud CX33: 4 vCPU, 8 GB, EUR 8.49 a month), and Qwen keeps running in Ollama on the office's
own computer (here, Hamza's Mac). The two talk only over Tailscale, the office's private network.

- People use the app at any time, at `https://<server name>`, from devices in the private network only.
- New documents wait in the queue and are read whenever the Mac is online. If the Mac sleeps
  halfway through a document, that document goes back to waiting; it is not marked failed.
- Documents never go to a closed model or a public address: the app refuses a model address
  outside the private network (`server/intake/model.js`).
- Nothing on the server is open to the internet. There is no public SSH; you log in with
  `tailscale ssh root@<server name>`.

## What the hosting company can and cannot see

- **The data on its disks is encrypted.** All of the app's data and its backups live in an
  encrypted area (`vault.sh`). Its key is kept in the Mac's keychain and is never written to the
  server, so a snapshot, a replaced drive or a server handed to the next customer shows only
  scrambled data.
- **Original documents leave the server once read.** Each day the Mac copies them and the
  server deletes its copies of those it has finished reading (`offload.sh`). The app then shows
  "kept on the office's own computer" when someone opens the original.
- **What stays on the server:** the figures the app took from each document, a short excerpt,
  and everything people enter.
- **The limit:** while the server runs with the area open, the server itself can read the data,
  so a hosting company acting against its customer, or someone who breaks into the running
  server, could too. Only a computer the family owns removes that.

## 1. Rent the server (Hamza)

Hetzner Cloud, server type **CX33**, location Nuremberg, Falkenstein or Helsinki, image
**Ubuntu 24.04**. No SSH key is needed. Hetzner emails a root password; keep it in the password
manager. After setup it only works in Hetzner's browser Console, the emergency way in.

## 2. Set it up (one command)

In the server's Console in the Hetzner Cloud Console, as root (this folder):

```
apt-get update && apt-get install -y git
git clone https://github.com/hamzabass16/family-office-deploy.git
cd family-office-deploy/server
bash setup.sh macbook-pro.tailf507de.ts.net
```

The argument is the Tailscale name of the computer that runs Ollama. The script installs security
updates (and keeps installing them), joins the server to Tailscale (open the link it prints and
sign in with the same personal Tailscale account as the Mac, never a BB Energy account), closes
every port to the internet, prepares the app on 127.0.0.1 with a private HTTPS address, and adds
a nightly backup, virus scan of the documents (ClamAV) and app update at 03:00.

## 3. Make the encrypted area (Hamza's Mac, once)

Make a key, keep it in the keychain and in the password manager, and send it to the server:

```
security add-generic-password -s FamilyOfficeVault -a "$USER" -w "$(openssl rand -base64 48)"
security find-generic-password -s FamilyOfficeVault -w | tailscale ssh root@<server name> /opt/family-office/vault.sh create
```

Copy the key into the password manager too (`security find-generic-password -s FamilyOfficeVault -w`).
Without it, the server's data cannot be opened again; the Mac's own backups are separate.

After a server restart the area is locked and the app is down until the Mac opens it again.
The Mac's daily job does this by itself (step 6); to do it at once:
`security find-generic-password -s FamilyOfficeVault -w | tailscale ssh root@<server name> /opt/family-office/vault.sh open`

## 4. Let the server reach Qwen on the Mac (Hamza's Mac)

Ollama keeps listening on the Mac only. Tailscale forwards port 11434 to it, for devices in
Hamza's own private network:

```
tailscale serve --bg --tcp 11434 tcp://localhost:11434
```

Dad and the accountant are not in that network: the server is *shared* with them from the
Tailscale admin page, and the Mac is not, so they can reach the app but never the model.
Stop the office copy on the Mac (`./stop.sh`) and remove its old app address with
`tailscale serve --https=443 off`, so there is only one office copy.

## 5. Move today's data across

On the Mac, with the office copy stopped, take a fresh backup and copy it into the encrypted area:

```
cd ~/Dev/Claude_Projects/family-office-local && ./backup.sh
rsync -a -e "tailscale ssh" ~/FamilyOfficeBackups/<newest>/ root@<server name>:/opt/family-office/vault/data/
tailscale ssh root@<server name> 'chown -R 1000:1000 /opt/family-office/vault/data && docker compose -f /opt/family-office/compose.yml restart'
```

This keeps every account, approved device and document. The first account on a new server can
otherwise only be made on the server itself.

## 6. The Mac's daily job

Put `pull-from-server.sh <server name>` at the start of the Mac's daily 13:00 job. It opens the
encrypted area if a restart locked it, copies the server's newest backup into
`~/FamilyOfficeData` (original documents are only ever added there), and then lets the server
delete the originals it has finished reading. The existing `backup.sh` and `offsite.sh` keep the
30 dated copies and the encrypted copy in Google Drive. When the Mac is away, it skips.

## Checking on it

- `tailscale ssh root@<server name>`, then `docker compose -f /opt/family-office/compose.yml logs --tail 50`
- `/opt/family-office/vault.sh status` shows whether the encrypted area is open.
- Virus scan findings: `/var/log/family-office-scan.log`.
- On the review screen, documents show "Waiting for the extraction model to start" while the Mac is offline.
