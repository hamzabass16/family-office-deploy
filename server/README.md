# The app on a small server, the model on the office's own computer

The cheapest setup that is always on: the app runs on a small rented Linux server (for example a
Hostinger KVM 2, 2 vCPU and 8 GB), and Qwen keeps running in Ollama on the office's own computer
(here, Hamza's Mac). The two talk only over Tailscale, the office's private network.

- People use the app at any time, at `https://<server name>`, from devices in the private network only.
- New documents wait in the queue and are read whenever the Mac is online. If the Mac sleeps
  halfway through a document, that document goes back to waiting; it is not marked failed.
- Documents never go to a closed model or a public address: the app refuses a model address
  outside the private network (`server/intake/model.js`).
- Nothing on the server is open to the internet. There is no public SSH; you log in with
  `tailscale ssh root@<server name>`.

What the server company can see: the app's data sits on its disks. That is the trade-off for the
price. The documents' contents only travel inside Tailscale's encrypted connections.

## 1. Rent the server (Hamza)

Hostinger VPS, KVM 2, a data centre in the EU, operating system **Ubuntu 24.04** (plain, no panel).
Set a long root password and keep it in the password manager; after setup it only works in
Hostinger's own browser terminal, which is the emergency way in.

## 2. Set it up (one command)

In Hostinger's browser terminal, as root (this folder):

```
apt-get update && apt-get install -y git
git clone https://github.com/hamzabass16/family-office-deploy.git
cd family-office-deploy/server
bash setup.sh macbook-pro.tailf507de.ts.net
```

The argument is the Tailscale name of the computer that runs Ollama. The script installs security
updates (and keeps installing them), joins the server to Tailscale (open the link it prints and
sign in with the same personal Tailscale account as the Mac, never a BB Energy account), closes
every port to the internet, starts the app on 127.0.0.1, gives it a private HTTPS address, and adds
a nightly backup at 03:00 followed by the newest app version.

## 3. Let the server reach Qwen on the Mac (Hamza's Mac)

Ollama keeps listening on the Mac only. Tailscale forwards port 11434 to it, for devices in
Hamza's own private network:

```
tailscale serve --bg --tcp 11434 tcp://localhost:11434
```

Dad and the accountant are not in that network: the server is *shared* with them from the
Tailscale admin page, and the Mac is not, so they can reach the app but never the model.
Stop the office copy on the Mac (`./stop.sh`) and remove its old app address with
`tailscale serve --https=443 off`, so there is only one office copy.

## 4. Move today's data across

On the Mac, with the office copy stopped, take a fresh backup and copy it to the server:

```
cd ~/Dev/Claude_Projects/family-office-local && ./backup.sh
rsync -a -e "tailscale ssh" ~/FamilyOfficeBackups/<newest>/ root@<server name>:/opt/family-office/data/
tailscale ssh root@<server name> 'chown -R 1000:1000 /opt/family-office/data && docker compose -f /opt/family-office/compose.yml restart'
```

This keeps every account, approved device and document. The first account on a new server can
otherwise only be made on the server itself.

## 5. Keep the Mac's backups

Put `pull-from-server.sh <server name>` at the start of the Mac's daily 13:00 job. It copies the
server's newest backup into `~/FamilyOfficeData`, and the existing `backup.sh` and `offsite.sh`
keep the 30 dated copies and the encrypted copy in Google Drive. When the Mac is away, it skips.

## Checking on it

- `tailscale ssh root@<server name>`, then `docker compose -f /opt/family-office/compose.yml logs --tail 50`
- On the review screen, documents show "Waiting for the extraction model to start" while the Mac is offline.
