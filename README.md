# Automated Local Web Server Deployment and Configuration Management using Terraform and Puppet

## 1. Project Objective

This project implements a reproducible, **100% local** **Infrastructure as Code (IaC)** and **Configuration Management** pipeline for deploying and maintaining an Nginx web server. **It runs strictly on local Docker Desktop — no AWS, cloud infrastructure, virtual machines, or paid services are used.**

- **Terraform** (`1.17.1`, `kreuzwerker/docker` `~> 3.0`) automates infrastructure provisioning by building a custom Debian 12 Docker image (`linux/arm64` on Apple Silicon, `linux/amd64` on Intel/AMD), creating and starting the container, mapping ports, and mounting local project directories with portable paths.
- **Puppet Agent** (`8.10.0`) executes declaratively inside the container to install/verify Nginx, deploy website files and server configuration, manage the Nginx service without `systemd`, maintain idempotency, and automatically remediate configuration and service drift.
- **Nginx** (`1.22.1`) serves a responsive DevOps dashboard at `http://localhost:8082` and exposes a plain-text health endpoint at `http://localhost:8082/health`.

---

## 2. Architecture and Workflow

```text
+-----------------------------------------------------------------------+
|                Host Machine (macOS / Windows / Linux)                 |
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
|            Docker Container (Debian 12 Bookworm - Multi-Arch)         |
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
terraform-puppet-webserver/
├── .gitattributes              # Enforces Unix LF line endings on Windows/macOS checkouts
├── .gitignore                  # Excludes Terraform state, .terraform/, logs, secrets, .DS_Store
├── docker/
│   └── Dockerfile              # Debian 12 image with Puppet 8.10.0, Nginx 1.22.1, curl, procps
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
   - Uses `abspath("${path.module}/../...")` in `locals` for portable paths across macOS, Linux, and Windows to `docker/`, `puppet/`, and `website/` (no hardcoded home directory paths).
   - **`docker_image.webserver`**: Builds the custom image from `docker/Dockerfile` and tracks `filesha256` of the `Dockerfile` in `triggers`.
   - **`docker_container.webserver`**: Starts `terraform-puppet-nginx` with `init = true`, `restart = "unless-stopped"`, maps `0.0.0.0:8082 -> 80/tcp`, and bind-mounts `./puppet` to `/opt/puppet` and `./website` to `/opt/website`.
   - **`terraform_data.puppet_apply`**: Depends on `docker_container.webserver` and re-triggers whenever the container ID or SHA-256 of `site.pp` or `nginx.conf` changes. Runs `docker exec terraform-puppet-nginx` using Puppet's embedded Ruby (`/opt/puppetlabs/puppet/bin/ruby`) to invoke `puppet apply --detailed-exitcodes /opt/puppet/manifests/site.pp` without relying on host `/bin/sh` (so `terraform apply` works on both macOS/Linux and Windows), treating Puppet exit codes `0` (no changes) and `2` (changes applied cleanly) as success and failing on `4` or `6`.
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

## 9. Fresh-Machine Setup Guide (macOS & Windows)

Follow these steps to demonstrate the project on any fresh macOS or Windows laptop. **This project uses local Docker Desktop only — no AWS account, cloud credentials, or virtual machines are required.** Because local `.terraform/` and `*.tfstate` files are excluded by `.gitignore`, a fresh clone initializes its own clean provider binary and state on the host laptop.

### Step 1: Install Prerequisites

#### On macOS (Apple Silicon or Intel)
1. **Git**: Run `xcode-select --install` (or `brew install git`).
2. **Docker Desktop**: Install [Docker Desktop for Mac](https://www.docker.com/products/docker-desktop/) and **start the Docker Desktop app** (wait until the whale icon shows running).
3. **Terraform (`>= 1.5.0`)**: Install via Homebrew:
   ```bash
   brew tap hashicorp/tap
   brew install hashicorp/tap/terraform
   ```

#### On Windows (10 / 11)
1. **Git**: Install [Git for Windows](https://git-scm.com/download/win).
2. **Docker Desktop**: Install [Docker Desktop for Windows](https://www.docker.com/products/docker-desktop/) with **WSL 2 backend enabled** and **start Docker Desktop** before running Terraform.
3. **Terraform (`>= 1.5.0`)**: Install via `winget` in PowerShell:
   ```powershell
   winget install Hashicorp.Terraform
   ```
   *(Close and reopen PowerShell after installing so `terraform` is available in `PATH`.)*

Verify all three tools work on either OS:
```bash
git --version
docker --version
docker info --format "{{.ServerVersion}} {{.Architecture}}"
terraform --version
```

### Step 2: Clone the Repository & Open the Terraform Folder
```bash
git clone https://github.com/AyanThara/terraform-puppet-webserver.git
cd terraform-puppet-webserver
cd terraform
```

### Step 3: Check That Port `8082` Is Free
This project maps host port **`8082`** to container port **`80`**. Check that nothing else is listening on `8082`:

- **macOS (Terminal)**:
  ```bash
  lsof -nP -iTCP:8082 -sTCP:LISTEN
  ```
  *(No output means port `8082` is free.)*

- **Windows (PowerShell)**:
  ```powershell
  Get-NetTCPConnection -LocalPort 8082 -ErrorAction SilentlyContinue
  ```
  *(Or in Command Prompt: `netstat -ano | findstr :8082`. No output means port `8082` is free.)*

*(If `8082` is already occupied on the demonstration laptop, pass `-var="host_port=8083"` to `terraform plan` / `terraform apply` and visit `http://localhost:8083` instead.)*

---

## 10. Deployment, Verification, and Teardown Commands

Run these commands inside `terraform-puppet-webserver/terraform`:

### 1. Deploy Infrastructure & Run Puppet
```bash
# 1. Initialize Terraform and download the kreuzwerker/docker provider
terraform init

# 2. Validate HCL syntax and configuration
terraform validate

# 3. Preview planned resources (Plan: 3 to add, 0 to change, 0 to destroy.)
terraform plan

# 4. Build image, start container, and execute Puppet inside it
terraform apply
```
*(Type `yes` when prompted, or pass `-auto-approve` to skip the prompt. First-time `terraform apply` takes a few minutes while downloading `debian:12-slim` and `puppet-agent`.)*

### 2. Verify Website and Health Endpoint
Open **`http://localhost:8082`** in any web browser to view the DevOps dashboard, or verify from the terminal:

- **macOS (Terminal)**:
  ```bash
  curl -sI http://localhost:8082
  curl -i http://localhost:8082/health
  ```
- **Windows (PowerShell)** *(use `curl.exe`, because `curl` is an alias for `Invoke-WebRequest` in PowerShell)*:
  ```powershell
  curl.exe -sI http://localhost:8082
  curl.exe -i http://localhost:8082/health
  ```

Expected responses:
- `http://localhost:8082`: `HTTP/1.1 200 OK`, `Server: nginx` (version hidden)
- `http://localhost:8082/health`: `HTTP/1.1 200 OK`, `Content-Type: text/plain`, `Content-Length: 2`, exact body `OK`

### 3. Verify Docker Container & Puppet Configuration
```bash
# Confirm container is running with 8082 -> 80 port mapping
docker ps --filter "name=terraform-puppet-nginx"

# Confirm Nginx is running inside the container
docker exec terraform-puppet-nginx service nginx status

# Confirm Puppet idempotency (second run reports zero changes, exit code 0)
docker exec terraform-puppet-nginx puppet apply --detailed-exitcodes /opt/puppet/manifests/site.pp
```

### 4. Safely Stop and Remove the Project (`terraform destroy`)
When finished with the demonstration, remove only the project's container, image, and Terraform state without touching unrelated Docker containers or images:

```bash
# Run from terraform-puppet-webserver/terraform
terraform destroy
```
*(Type `yes` when prompted, or use `terraform destroy -auto-approve`.)*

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
cd terraform-puppet-webserver/terraform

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
- **How are host mount paths kept portable across macOS and Windows?**
  `terraform/main.tf` computes host mount paths using `abspath("${path.module}/../...")` instead of hardcoding any user home directory.
- **How are both ARM64 (Apple Silicon) and x86_64 (Windows/Intel) supported?**
  `docker/Dockerfile` uses multi-arch `debian:12-slim` and installs `puppet-agent` (`8.10.0`) from Puppet's official Debian 12 APT repository, which provides both `arm64` and `amd64` packages.

Live Link : https://terraform-puppet-webserver-website.vercel.app/
