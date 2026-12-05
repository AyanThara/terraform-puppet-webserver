# Base image: Debian 12 (Bookworm) with multi-arch support (ARM64 on Apple Silicon)
FROM debian:12-slim

LABEL maintainer="DevOps College Project"
LABEL description="Debian 12 container with Puppet Agent 8 and Nginx for Terraform + Puppet deployment"

ENV DEBIAN_FRONTEND=noninteractive
ENV PATH="/opt/puppetlabs/bin:${PATH}"

# Install prerequisite tools, Nginx, curl, procps, and Puppet 8 repository
RUN apt-get update && apt-get install -y --no-install-recommends \
    ca-certificates \
    curl \
    gnupg \
    lsb-release \
    procps \
    nginx \
    && curl -fsSL -o /tmp/puppet8-release-bookworm.deb https://apt.puppet.com/puppet8-release-bookworm.deb \
    && dpkg -i /tmp/puppet8-release-bookworm.deb \
    && rm -f /tmp/puppet8-release-bookworm.deb \
    && apt-get update \
    && apt-get install -y --no-install-recommends puppet-agent \
    && ln -sf /opt/puppetlabs/bin/puppet /usr/local/bin/puppet \
    && ln -sf /opt/puppetlabs/bin/facter /usr/local/bin/facter \
    && apt-get clean \
    && rm -rf /var/lib/apt/lists/*

# Ensure web root directory exists and default nginx background service is stopped at build time
RUN mkdir -p /var/www/project /opt/puppet /opt/website

EXPOSE 80

# Keep container running without systemd so Puppet can manage Nginx inside it
CMD ["sleep", "infinity"]
