FROM debian:trixie

RUN apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends ca-certificates curl \
    && curl -fsSL https://enterprise.proxmox.com/debian/proxmox-archive-keyring-trixie.gpg \
        -o /usr/share/keyrings/proxmox-archive-keyring.gpg \
    && echo '136673be77aba35dcce385b28737689ad64fd785a797e57897589aed08db6e45  /usr/share/keyrings/proxmox-archive-keyring.gpg' | sha256sum -c - \
    && printf '%s\n' \
        'Types: deb' \
        'URIs: http://download.proxmox.com/debian/pdm' \
        'Suites: trixie' \
        'Components: pdm-no-subscription' \
        'Signed-By: /usr/share/keyrings/proxmox-archive-keyring.gpg' \
        > /etc/apt/sources.list.d/proxmox.sources \
    && apt-get update \
    && DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends \
        proxmox-datacenter-manager-container-meta rsyslog \
    && printf '\nEnabled: false\n' >> /etc/apt/sources.list.d/pdm-enterprise.sources \
    && install -d -m 1770 -o root -g www-data /etc/proxmox-datacenter-manager \
    && install -d -m 0755 -o www-data -g www-data /var/lib/proxmox-datacenter-manager \
    && rm -rf /var/lib/apt/lists/* \
    && rm /etc/apt/sources.list.d/pdm-enterprise.sources

COPY --chmod=755 docker-entrypoint.sh /usr/local/bin/docker-entrypoint.sh

EXPOSE 8443
VOLUME ["/etc/proxmox-datacenter-manager", "/var/lib/proxmox-datacenter-manager"]
CMD ["/usr/local/bin/docker-entrypoint.sh"]
