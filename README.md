# Proxmox Datacenter Manager in Docker

Run Proxmox Datacenter Manager (PDM) on Linux/amd64 using Debian Trixie and the signed Proxmox no-subscription repository. The image installs `proxmox-datacenter-manager-container-meta` and starts the privileged API and the HTTPS API. [Proxmox installation guide](https://pdm.proxmox.com/docs/installation.html#install-proxmox-datacenter-manager-on-debian)

Run the commands below from the repository root.

## Password setup

Create a file named `.secrets/pdm-root-password` containing only the password you want to use for `root@pam`. Use one line of UTF-8 text without a BOM. The `.secrets/` directory is excluded from Git and the Docker build context.

The entrypoint reads the mounted secret on each start and sets the Linux root password. To rotate that password, update the secret and recreate the container or restart the Kubernetes Deployment. Use the PDM realm (`user@pdm`) for additional local accounts. PDM stores their password hashes and access configuration in the persistent configuration directory. [Proxmox authentication realms](https://pdm.proxmox.com/docs/access-control.html)

## Docker Compose

```sh
docker compose up -d --build
docker compose ps
docker compose logs -f pdm
```

Open [https://localhost:8443](https://localhost:8443) and sign in as `root@pam`. The port is bound to localhost and PDM generates a self-signed TLS certificate by default.

Compose reads `.secrets/pdm-root-password` by default. Set `PDM_ROOT_PASSWORD_FILE` to use a different file. After changing the password file, run `docker compose up -d --force-recreate`. After changing the Dockerfile or entrypoint, run `docker compose up -d --build`.

## Kubernetes

Use a Linux/amd64 cluster and a default StorageClass that supports `ReadWriteOnce` volumes and permits the init container to set directory ownership. The [Kustomize base](kubernetes/kustomization.yaml) provides one PDM replica, a ClusterIP Service on port 8443, and two PVCs. The Deployment uses a memory-backed `emptyDir` for `/run`.

1. Make the image available to your cluster. For a registry-backed deployment, replace the example image reference below, build and push it, then set `images[].newName` and `images[].newTag` in `kubernetes/kustomization.yaml` to match. For a local cluster, load `pdm-docker:local` using the cluster's image-loading workflow.

   ```sh
   docker build --platform linux/amd64 -t registry.example.com/pdm-docker:1 .
   docker push registry.example.com/pdm-docker:1
   ```

2. Create the Secret in the Deployment's namespace and apply the base. Replace `default` consistently if you use another namespace.

   ```sh
   kubectl -n default create secret generic pdm-root-password --from-file=root-password=.secrets/pdm-root-password
   kubectl -n default apply -k kubernetes
   kubectl -n default rollout status deployment/pdm
   kubectl -n default port-forward svc/pdm 8443:8443
   ```

3. Open [https://localhost:8443](https://localhost:8443) and sign in as `root@pam`. If Compose is already using port 8443, forward `18443:8443` and open [https://localhost:18443](https://localhost:18443).

The standalone [Secret YAML](kubernetes/pdm-root-password.secret.yaml) is a template outside the Kustomize resource list. To use it, copy it into `.secrets/`, replace the placeholder in the copy, and apply that copy in the Deployment's namespace instead of running `kubectl create secret`.

To rotate the Kubernetes password after the initial setup, update the file, replace the Secret data, and restart the Deployment.

```sh
kubectl -n default create secret generic pdm-root-password --from-file=root-password=.secrets/pdm-root-password --dry-run=client -o yaml | kubectl -n default apply -f -
kubectl -n default rollout restart deployment/pdm
kubectl -n default rollout status deployment/pdm
```

## Persistent storage

| Volume or claim | Mounted at | Contents | Kubernetes request |
| --- | --- | --- | --- |
| `pdm-config` | `/etc/proxmox-datacenter-manager` | Remotes, PDM accounts and permissions, authentication settings, TLS certificates | 1 GiB |
| `pdm-state` | `/var/lib/proxmox-datacenter-manager` | Job state and metrics history | 10 GiB |

Compose container recreation and Kubernetes Pod replacement reuse their respective storage. `docker compose down` keeps the named volumes. `docker compose down -v` removes them. In Kubernetes, keep the PVCs when replacing the Deployment. Deleting a claim can also delete the underlying storage, depending on its reclaim policy.

## Troubleshooting

| Symptom | What to check |
| --- | --- |
| `api not running as api user or group (got uid 0 gid 0)` | Compose may be using an older image that starts the API directly. Run `docker compose up -d --build` to pick up the entrypoint. |
| `secret "pdm-root-password" not found` | Create the Secret in the Deployment's namespace. Confirm the Secret is named `pdm-root-password` and contains a key named `root-password`. |
| `Unable to open syslog` while HTTPS still works | PDM falls back to stderr when the systemd journal socket is unavailable in the container. |
| `failed to collect blockdev statistics for '/'` | Docker's overlay root filesystem cannot provide the block-device counters PDM requests for its local host. PDM 1.2.1 has no documented setting to disable that collector. The metric collection interval controls remote polling. The Kubernetes Deployment sets `PDM_SUPPRESS_ROOT_DISK_WARNING=1` to omit this exact message from container logs. Set it to `0` to show it again. |

## Validation

```sh
docker compose config -q
kubectl kustomize kubernetes
```

Compose was tested on Docker Desktop Linux/amd64 with PDM 1.2.1. HTTPS, `root@pam` login, and a test `@pdm` login worked after forced container recreation. The Kubernetes manifests were rendered locally. A live cluster deployment remains untested.
