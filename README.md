# Automated Local Web Server Deployment and Configuration Management using Terraform and Puppet

## 1. Project Objective

This project implements a reproducible, fully local **Infrastructure as Code (IaC)** and **Configuration Management** pipeline for deploying and maintaining an Nginx web server without using cloud providers, virtual machines, or Kubernetes.

- **Terraform** (`1.17.1`, `kreuzwerker/docker` `~> 3.0`) automates infrastructure provisioning by building a custom Debian 12 ARM64 Docker image, creating and starting the container, mapping ports, and mounting local project directories.
- **Puppet Agent** (`8.10.0`) executes declaratively inside the container to install/verify Nginx, deploy website files and server configuration, manage the Nginx service without `systemd`, maintain idempotency, and automatically remediate configuration and service drift.
- **Nginx** (`1.22.1`) serves a responsive DevOps dashboard at `http://localhost:8082` and exposes a plain-text health endpoint at `http://localhost:8082/health`.

-----

## 2. Architecture and Workflow

```text
+-----------------------------------------------------------------------+
|                Host Machine (macOS Apple Silicon ARM64)               |
|                                                                       |
|  1. Terraform 1.17.1 (kreuzwerker/docker ~> 3.0)                      |
|     - Builds custom image from docker/Dockerfile                      |
|     - Creates container "terraform-puppet-nginx" (init = true)        |
|     - Maps host port 8082 -> container port 80                        |
|     - Mounts ./puppet  -> /opt/puppet                                 |
|     - Mounts ./website -> /opt/website                                |
|     - Executes "docker exec ... puppet apply --detailed-exitcodes"    |
+-----------------------------------+-----------------------------------+
                                    |
                                    v
+-----------------------------------------------------------------------+
|            Docker Container (Debian 12 Bookworm - ARM64)              |
|            PID 1: /sbin/docker-init -- sleep infinity                 |
|                                                                       |
|  2. Puppet Agent 8.10.0 (/opt/puppet/manifests/site.pp)               |
|     - Package['nginx']: ensures Nginx 1.22.1 is installed             |
|     - File['/var/www/project']: syncs /opt/website (recursive/purged) |
|     - File['/etc/nginx/nginx.conf']: deploys config, notifies service |
|     - Service['nginx']: manages /etc/init.d/nginx (provider => base)  |
|                                                                       |
|  3. Nginx Web Server (Container Port 80 -> Host Port 8082)            |
|     - Serves /var/www/project/index.html at http://localhost:8082     |
|     - Exposes GET /health returning HTTP 200 plain text "OK"          |
|     - Hides server version via "server_tokens off;"                   |
+-----------------------------------------------------------------------+
```

### End-to-End Execution Workflow
1. **Provisioning**: `terraform apply` builds the custom Debian 12 ARM64 image and launches `terraform-puppet-nginx` with `--init` (`init = true`), port `8082:80`, and host bind mounts.
2. **Configuration**: `terraform_data.puppet_apply` triggers `docker exec` to run `puppet apply --detailed-exitcodes /opt/puppet/manifests/site.pp` inside the container.
3. **Web Serving**: Nginx runs in the background while `/sbin/docker-init -- sleep infinity` keeps the container alive and reaps exited child processes cleanly without `systemd`.
4. **Verification**: The dashboard (`http://localhost:8082`) and `/health` endpoint (`http://localhost:8082/health`) respond with HTTP `200`.
5. **Idempotency & Drift Remediation**: Subsequent Puppet runs perform zero changes when the container matches desired state, and automatically restore drifted files, config settings, or stopped services.

---

## 3. Tools and Technologies

| Tool / Technology | Role in Project | Verified Version / Target |
|---|---|---|
| **Terraform** | Infrastructure provisioning (`kreuzwerker/docker` `~> 3.0`) | `1.17.1` |
| **Docker Desktop** | Local container runtime on macOS Apple Silicon | `29.2.1` |
| **Debian 12 (Bookworm)** | Container operating system (`debian:12-slim`) | `linux/arm64` (`aarch64`) |
| **Puppet Agent** | Declarative configuration management & drift correction | `8.10.0` (`puppet-agent`) |
| **Nginx** | Web server & `/health` endpoint | `1.22.1` |
| **HTML / CSS / JS** | Responsive DevOps dashboard with live browser checks | Vanilla Web Stack |

---

## 4. Folder Structure

```text
Terraform-Puppet-WebServer/
├── .gitignore                  # Excludes Terraform state, .terraform/, logs, secrets, .DS_Store
├── docker/
│   └── Dockerfile              # Debian 12 ARM64 image with Puppet 8.10.0, Nginx 1.22.1, curl, procps
├── terraform/
│   ├── .terraform.lock.hcl     # Provider dependency lock file (tracked in Git)
│   ├── versions.tf             # Terraform >= 1.5.0 & kreuzwerker/docker (~> 3.0) provider
│   ├── variables.tf            # Image, container, host_port (8082), container_port (80)
│   ├── main.tf                 # Image build, container creation, bind mounts, Puppet provisioner
│   └── outputs.tf              # Image ID/name, container ID/name, website & health URLs
├── puppet/
│   ├── manifests/
│   │   └── site.pp             # Idempotent Puppet manifest managing 4 resources
│   └── files/
│       └── nginx.conf          # Nginx config (port 80, server_tokens off, /health -> "OK")
├── website/
│   ├── index.html              # DevOps dashboard HTML
│   ├── style.css               # Responsive dark-theme styling
│   └── script.js               # Live browser fetch checks for /health & Server header
├── screenshots/                # Project submission screenshots
└── README.md                   # Complete documentation, testing guide, and viva notes
```

---

## 5. Docker Container Setup (`docker/Dockerfile`)

The container image is defined in `docker/Dockerfile` and built natively for Apple Silicon (`aarch64`) using `debian:12-slim`:

- **Base OS**: `FROM debian:12-slim` (Debian 12 Bookworm).
- **Packages Installed**:
  - `ca-certificates`, `curl`, `gnupg`, `lsb-release`, `procps` (provides `ps` and process utilities), and `nginx` (`1.22.1`).
  - Installs Puppet's official Bookworm APT repository package (`puppet8-release-bookworm.deb` from `apt.puppet.com`) and installs `puppet-agent` (`8.10.0`).
- **PATH & Symlinks**: Sets `ENV PATH="/opt/puppetlabs/bin:${PATH}"` and symlinks `/opt/puppetlabs/bin/puppet` and `/opt/puppetlabs/bin/facter` to `/usr/local/bin/` so `puppet` runs directly in `docker exec`.
- **Directories**: Creates `/var/www/project`, `/opt/puppet`, and `/opt/website`.
- **Entrypoint / Keep-Alive Strategy**: `EXPOSE 80` and `CMD ["sleep", "infinity"]` keep the container running without `systemd`. When Terraform launches the container with `init = true`, Docker wraps `sleep infinity` under `/sbin/docker-init` (`tini`) as PID 1 so stopped or restarted Nginx master processes are reaped cleanly with zero zombie processes.

---

## 6. Terraform Infrastructure Provisioning (`terraform/`)

Terraform manages the entire container lifecycle declaratively across four files:

1. **`terraform/versions.tf`**:
   - Requires Terraform `>= 1.5.0` and provider `kreuzwerker/docker` version `~> 3.0`, configured with `provider "docker" {}`.
2. **`terraform/variables.tf`**:
   - `image_name`: `"terraform-puppet-webserver:debian12"`
   - `container_name`: `"terraform-puppet-nginx"`
   - `host_port`: `8082` (chosen to avoid conflicts with services already listening on `8080`/`8081`)
   - `container_port`: `80`
3. **`terraform/main.tf`**:
   - Uses `abspath("${path.module}/../...")` in `locals` for portable macOS paths to `docker/`, `puppet/`, and `website/`.
   - **`docker_image.webserver`**: Builds the custom image from `docker/Dockerfile` and tracks `filesha256` of the `Dockerfile` in `triggers`.
   - **`docker_container.webserver`**: Starts `terraform-puppet-nginx` with `init = true`, `restart = "unless-stopped"`, maps `0.0.0.0:8082 -> 80/tcp`, and bind-mounts `./puppet` to `/opt/puppet` and `./website` to `/opt/website`.
   - **`terraform_data.puppet_apply`**: Depends on `docker_container.webserver` and re-triggers whenever the container ID or SHA-256 of `site.pp` or `nginx.conf` changes. Runs `docker exec terraform-puppet-nginx puppet apply --detailed-exitcodes /opt/puppet/manifests/site.pp` via `local-exec`, treating Puppet exit codes `0` (no changes) and `2` (changes applied cleanly) as success and failing on `4` or `6`.
4. **`terraform/outputs.tf`**:
   - Outputs `image_id`, `image_name`, `container_id`, `container_name`, `website_url` (`http://localhost:8082`), and `health_check_url` (`http://localhost:8082/health`).

---

## 7. Puppet Configuration Management (`puppet/manifests/site.pp`)

Once the container is running, Puppet applies `puppet/manifests/site.pp` using four declarative resources:

1. **`package { 'nginx': }`**:
   - `ensure => installed` — guarantees the Nginx package is present in the container.
2. **`file { '/var/www/project': }`**:
   - `ensure => directory`, `source => '/opt/website'`, `recurse => true`, `purge => true`, `owner => 'www-data'`, `group => 'www-data'`, `mode => 'u+rwX,go+rX,go-w'`, `require => Package['nginx']`.
   - Creates `/var/www/project` with `0755`, copies `index.html`, `style.css`, and `script.js` with `0644`, and purges untracked drift files.
3. **`file { '/etc/nginx/nginx.conf': }`**:
   - `ensure => file`, `source => '/opt/puppet/files/nginx.conf'`, `owner => 'root'`, `group => 'root'`, `mode => '0644'`, `require => Package['nginx']`, `notify => Service['nginx']`.
   - Deploys the managed Nginx configuration and automatically triggers a service restart if the file content changes.
4. **`service { 'nginx': }`**:
   - `ensure => running`, `provider => 'base'`, `hasstatus => true`, with `status`, `start`, `stop`, and `restart` pointing to `/etc/init.d/nginx`.
   - Depends on `Package['nginx']`, `File['/var/www/project']`, and `File['/etc/nginx/nginx.conf']` so Nginx starts and serves the website without needing `systemd`.

---

## 8. Nginx Web Server Configuration (`puppet/files/nginx.conf`)

Nginx is configured with a self-contained `/etc/nginx/nginx.conf` deployed by Puppet:

- Runs worker processes as `www-data` with `pid /run/nginx.pid;` and includes `/etc/nginx/mime.types`.
- **`server_tokens off;`**: Hides the Nginx version number in HTTP response headers (`Server: nginx`) and error pages.
- **Default Server (`listen 80 default_server;` / `listen [::]:80 default_server;`)**:
  - Document root: `/var/www/project` with default index `index.html`.
  - `location = /health`: Sets `default_type text/plain;` and returns HTTP `200` with exact body `OK`.
  - `location /`: Serves static files via `try_files $uri $uri/ =404;`.

---

## 9. Prerequisites and Setup (macOS Apple Silicon)

Ensure the following are installed and running on macOS:
- **Docker Desktop** (`29.2.1` or newer, running)
- **Terraform** (`>= 1.5.0`, tested with `1.17.1`)
- **curl** (pre-installed on macOS)
- **Git** (for version control)

Verify prerequisites and move into the Terraform directory:

```bash
docker --version
docker info --format '{{.ServerVersion}} {{.Architecture}}'
terraform --version
cd Terraform-Puppet-WebServer/terraform
```

Ensure host port `8082` is free before deploying (`lsof -nP -iTCP:8082 -sTCP:LISTEN`).

---

## 10. Deployment and Verification Commands

Run all Terraform commands from `Terraform-Puppet-WebServer/terraform`:

```bash
# 1. Initialize providers (.terraform.lock.hcl is already tracked)
terraform init

# 2. Check formatting and validate configuration
terraform fmt -check -diff
terraform validate

# 3. Preview execution plan (3 resources to add)
terraform plan

# 4. Build image, start container, and run Puppet
terraform apply -auto-approve

# 5. View Terraform outputs and state
terraform output
terraform state list
```

### Website and Health-Check Verification
Open `http://localhost:8082` in your browser or verify with `curl`:

```bash
# Verify container is running with 8082->80 mapping
docker ps --filter "name=terraform-puppet-nginx"

# Verify Nginx process inside container
docker exec terraform-puppet-nginx service nginx status

# Verify HTTP 200 and Server header (version hidden)
curl -sI http://localhost:8082

# Verify /health endpoint returns exact body "OK"
curl -sS http://localhost:8082/health
curl -i http://localhost:8082/health
```

Expected responses:
- `http://localhost:8082`: `HTTP/1.1 200 OK`, `Server: nginx`
- `http://localhost:8082/health`: `HTTP/1.1 200 OK`, `Content-Type: text/plain`, `Content-Length: 2`, exact body `OK`

---

## 11. Puppet Idempotency Testing

Idempotency guarantees that applying the same Puppet manifest repeatedly produces zero unintended changes once the server is in its desired state.

Run the exact same command twice without editing any files:

```bash
# Run 1
docker exec terraform-puppet-nginx puppet apply --detailed-exitcodes /opt/puppet/manifests/site.pp
echo "Run 1 exit code: $?"

# Run 2
docker exec terraform-puppet-nginx puppet apply --detailed-exitcodes /opt/puppet/manifests/site.pp
echo "Run 2 exit code: $?"
```

- **Expected result**: Both Run 1 and Run 2 return exit code **`0`** (`Notice: Applied catalog ...` with zero resource changes).

---

## 12. Configuration Drift Correction

Demonstrates Puppet detecting and repairing an unauthorized change to `/etc/nginx/nginx.conf` inside the container:

```bash
# 1. Confirm current managed setting
docker exec terraform-puppet-nginx grep -n "server_tokens" /etc/nginx/nginx.conf

# 2. Introduce deliberate drift inside the container (off -> on)
docker exec terraform-puppet-nginx sed -i 's/server_tokens off;/server_tokens on;/' /etc/nginx/nginx.conf
docker exec terraform-puppet-nginx grep -n "server_tokens" /etc/nginx/nginx.conf

# 3. Run Puppet to detect and correct drift
docker exec terraform-puppet-nginx puppet apply --detailed-exitcodes /opt/puppet/manifests/site.pp
echo "Exit code: $?"

# 4. Verify restored setting, running Nginx, and HTTP 200
docker exec terraform-puppet-nginx grep -n "server_tokens" /etc/nginx/nginx.conf
docker exec terraform-puppet-nginx service nginx status
curl -sI http://localhost:8082
```

- **Expected result**: Puppet detects the checksum mismatch, restores `server_tokens off;`, triggers `Service[nginx]` refresh, and exits with code **`2`**. Nginx stays running and `http://localhost:8082` returns `HTTP/1.1 200 OK` with `Server: nginx`.

---

## 13. Service Drift Correction

Demonstrates Puppet detecting a stopped Nginx service inside the container and starting it automatically:

```bash
# 1. Stop Nginx inside the project container only
docker exec terraform-puppet-nginx service nginx stop

# 2. Confirm Nginx is stopped (expected exit code: 3)
docker exec terraform-puppet-nginx service nginx status
echo "Stopped status exit code: $?"

# 3. Run Puppet to remediate service drift
docker exec terraform-puppet-nginx puppet apply --detailed-exitcodes /opt/puppet/manifests/site.pp
echo "Exit code: $?"

# 4. Confirm Nginx is running and /health returns exact "OK"
docker exec terraform-puppet-nginx service nginx status
curl -sS http://localhost:8082/health
```

- **Expected result**: Puppet detects `ensure changed 'stopped' to 'running'`, starts Nginx, exits with code **`2`**, and `http://localhost:8082/health` returns `OK`.

---

## 14. Terraform Destroy and Recreation

### Pre-Destroy Safety Checks
Before destroying, inspect Terraform state and verify the exact destroy plan so unrelated containers and images remain untouched:

```bash
cd Terraform-Puppet-WebServer/terraform

# Verify only the 3 project resources are in state
terraform state list

# Inspect details of each resource
for r in $(terraform state list); do terraform state show "$r"; done

# Confirm no unrelated container uses the project image
docker ps -a --filter "ancestor=terraform-puppet-webserver:debian12"

# Preview exact destroy plan (Plan: 0 to add, 0 to change, 3 to destroy.)
terraform plan -destroy
```

### Destroy and Recreate
```bash
# Destroy only project-managed container, image, and trigger state
terraform destroy -auto-approve

# Confirm state is empty and project container/image are removed
terraform state list
docker ps -a --filter "name=terraform-puppet-nginx"

# Recreate the entire stack from scratch
terraform apply -auto-approve

# Verify recreated container, website, and /health endpoint
docker ps --filter "name=terraform-puppet-nginx"
curl -sI http://localhost:8082
curl -sS http://localhost:8082/health
```

---

## 15. Screenshot Checklist for Submission

Save the following 9 screenshots inside `screenshots/` before final submission:

- [ ] `01-folder-structure.png` — Project directory tree showing `docker/`, `terraform/`, `puppet/`, `website/`, `screenshots/`, `.gitignore`, and `README.md`.
- [ ] `02-terraform-init-plan-apply.png` — Terminal output of `terraform init`, `terraform validate`, `terraform plan`, and `terraform apply` completing cleanly.
- [ ] `03-docker-container-running.png` — `docker ps` showing `terraform-puppet-nginx` running (`0.0.0.0:8082->80/tcp`) and `service nginx status` reporting `nginx is running.`.
- [ ] `04-website-dashboard.png` — Browser open at `http://localhost:8082` showing the live status cards (`HTTP 200 (OK)` and `Server: nginx`).
- [ ] `05-puppet-idempotency.png` — Terminal output of two consecutive `puppet apply --detailed-exitcodes /opt/puppet/manifests/site.pp` runs returning exit code `0`.
- [ ] `06-configuration-drift.png` — Terminal showing `server_tokens` drifted to `on`, Puppet restoring `server_tokens off;` (exit code `2`), and `curl -sI http://localhost:8082` returning `HTTP/1.1 200 OK`.
- [ ] `07-service-drift.png` — Terminal showing `service nginx stop`, `service nginx status` (exit code `3`), Puppet starting Nginx (exit code `2`), and `curl -sS http://localhost:8082/health` returning `OK`.
- [ ] `08-terraform-destroy-recreate.png` — Terminal showing `terraform plan -destroy`, `terraform destroy` (`3 destroyed`), and fresh `terraform apply` (`3 added`).
- [ ] `09-final-health-check.png` — Terminal showing `curl -i http://localhost:8082/health` returning `HTTP/1.1 200 OK` with body `OK`, alongside `terraform output`.

---

## 16. Troubleshooting and Viva Notes

### Troubleshooting
1. **Host port `8082` already in use**:
   - Check with `lsof -nP -iTCP:8082 -sTCP:LISTEN` or deploy on another port with `terraform apply -var="host_port=8083"`.
2. **Docker daemon not running**:
   - Start Docker Desktop and wait until `docker info` succeeds.
3. **`puppet` command not found inside container**:
   - `puppet-agent` installs under `/opt/puppetlabs/bin/puppet`; `docker/Dockerfile` adds it to `PATH` and symlinks `/usr/local/bin/puppet`.
4. **Why `systemd` is avoided and why `init = true` matters**:
   - Containers without `systemd` running `sleep infinity` as PID 1 do not reap reparented daemon processes, which can leave `[nginx] <defunct>` zombies and cause `/etc/init.d/nginx restart` or `stop` to time out. Enabling `init = true` on `docker_container.webserver` runs `/sbin/docker-init` (`tini`) as PID 1 to reap exited children cleanly, while Puppet manages Nginx using `provider => 'base'` and `/etc/init.d/nginx`.

### Viva Quick-Reference Q&A
- **Why combine Terraform and Puppet?**
  Terraform handles **Infrastructure as Code (IaC)** (building the image, creating the container, port mapping, and mounts), while Puppet handles **Configuration Management** (software installation, website syncing, `nginx.conf` deployment, service state, and drift remediation inside the container).
- **What does `--detailed-exitcodes` mean in Puppet?**
  `0` = succeeded with no changes (idempotent); `2` = succeeded with changes applied; `4` or `6` = failures occurred.
- **How are macOS paths kept portable in Terraform?**
  `terraform/main.tf` computes host mount paths using `abspath("${path.module}/../...")` instead of hardcoding any user home directory.
- **How is ARM64 compatibility ensured?**
  `docker/Dockerfile` uses multi-arch `debian:12-slim` and installs `puppet-agent` (`8.10.0`) from Puppet's official Debian 12 `arm64` APT repository.
