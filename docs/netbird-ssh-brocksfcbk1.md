# Netbird SSH — BROCKSFCBK1

Verified working: 2026-11-23

## Prerequisites
- Local Netbird up with SSH client capability
- Peer `brocksfcbk1` online on the mesh
- Peer Netbird SSH server enabled with privileged access:
  `netbird up --allow-server-ssh --enable-ssh-root`
- Local OS user on peer: `robb_`

## Peer details
- Hostname: `BROCKSFCBK1`
- Netbird FQDN: `brocksfcbk1.netbird.cloud` (verified)
- Short name: `brocksfcbk1`
- Netbird IP: `100.110.38.3`
- Username: `robb_` (domain-style: `brocksfcbk1\robb_`)

## Successful connection commands

### Preferred — Netbird FQDN (verified)

```powershell
netbird ssh robb_@brocksfcbk1.netbird.cloud "hostname; whoami"
```

### By short peer name

```powershell
netbird ssh robb_@brocksfcbk1 "hostname; whoami"
```

### By Netbird IP

```powershell
netbird ssh robb_@100.110.38.3 "hostname; whoami"
```

### Interactive shell

```powershell
netbird ssh robb_@brocksfcbk1.netbird.cloud
```

## Notes
- Prefer the FQDN `brocksfcbk1.netbird.cloud` over the IP when possible.
- Use `netbird ssh` (JWT/SSO). Plain `ssh` to the Netbird IP only offers password and will not satisfy `NetBird-JWT-Required`.
- Do not pass a bare leading `--` before the remote command on Windows peers; it can break the remote PowerShell parser. Quote the command string instead.
- First connect may open a browser for Netbird SSO (`robb@cyber.net`).
- Peer may print ExecutionPolicy warnings for PowerShell profiles; harmless for command execution.
- Status check: `netbird status` / `netbird status --detail`
