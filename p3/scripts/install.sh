#!/usr/bin/env bash
set -euo pipefail

# Ensure the script runs on a supported Linux environment with root/sudo access.
require_privileges() {
    # Purpose: Check whether the current user is root or has sudo available.
    # Arguments: None.
    # Returns: 0 if privileges are available, exits non-zero otherwise.
    if [[ "${EUID}" -eq 0 ]]; then
        SUDO=""
    elif command -v sudo >/dev/null 2>&1; then
        SUDO="sudo"
    else
        echo "Error: root privileges or sudo are required." >&2
        exit 1
    fi
}

install_prerequisites() {
    # Purpose: Install base packages required for repository management and downloads.
    # Arguments: None.
    # Returns: 0 on success.
    echo "[INFO] Installing base prerequisites..."
    ${SUDO} apt-get update -y
    ${SUDO} apt-get install -y ca-certificates curl gnupg lsb-release
}

install_docker() {
    # Purpose: Install Docker Engine if not already present and enable the service.
    # Arguments: None.
    # Returns: 0 on success.
    if command -v docker >/dev/null 2>&1; then
        echo "[INFO] Docker is already installed: $(docker --version)"
    else
        echo "[INFO] Installing Docker Engine..."
        install_prerequisites
        ${SUDO} install -m 0755 -d /etc/apt/keyrings
        curl -fsSL https://download.docker.com/linux/debian/gpg | ${SUDO} gpg --dearmor -o /etc/apt/keyrings/docker.gpg
        ${SUDO} chmod a+r /etc/apt/keyrings/docker.gpg

        # Adapt 'debian' / codename if you run Ubuntu or another distro.
        . /etc/os-release
        echo \
            "deb [arch=$(dpkg --print-architecture) signed-by=/etc/apt/keyrings/docker.gpg] https://download.docker.com/linux/${ID} \
            ${VERSION_CODENAME} stable" | ${SUDO} tee /etc/apt/sources.list.d/docker.list >/dev/null

        ${SUDO} apt-get update -y
        ${SUDO} apt-get install -y docker-ce docker-ce-cli containerd.io docker-buildx-plugin docker-compose-plugin
    fi

    ${SUDO} systemctl enable --now docker

    if id -nG "${USER}" | grep -qw "docker"; then
        echo "[INFO] User '${USER}' is already in the docker group."
    else
        echo "[INFO] Adding '${USER}' to the docker group..."
        ${SUDO} usermod -aG docker "${USER}"
        echo "[WARN] Re-open your shell session for non-sudo docker group membership to take effect."
    fi
}

install_kubectl() {
    # Purpose: Install the latest stable kubectl binary if not already available.
    # Arguments: None.
    # Returns: 0 on success.
    if command -v kubectl >/dev/null 2>&1; then
        echo "[INFO] kubectl is already installed: $(kubectl version --client --short 2>/dev/null || kubectl version --client)"
        return 0
    fi

    echo "[INFO] Installing kubectl..."
    local arch version tmp_bin
    arch="$(uname -m)"
    case "${arch}" in
        x86_64) arch="amd64" ;;
        aarch64|arm64) arch="arm64" ;;
        *)
            echo "Error: unsupported architecture '${arch}'." >&2
            exit 1
            ;;
    esac

    version="$(curl -fsSL https://dl.k8s.io/release/stable.txt)"
    tmp_bin="$(mktemp)"
    curl -fsSL "https://dl.k8s.io/release/${version}/bin/linux/${arch}/kubectl" -o "${tmp_bin}"
    ${SUDO} install -o root -g root -m 0755 "${tmp_bin}" /usr/local/bin/kubectl
    rm -f "${tmp_bin}"
    echo "[INFO] Installed kubectl ${version}."
}

install_k3d() {
    # Purpose: Install k3d using the official upstream installation script if missing.
    # Arguments: None.
    # Returns: 0 on success.
    if command -v k3d >/dev/null 2>&1; then
        echo "[INFO] k3d is already installed: $(k3d version)"
        return 0
    fi

    echo "[INFO] Installing k3d..."
    curl -fsSL https://raw.githubusercontent.com/k3d-io/k3d/main/install.sh | ${SUDO} bash
    echo "[INFO] Installed k3d: $(k3d version)"
}

verify_installation() {
    # Purpose: Verify that Docker, kubectl, and k3d binaries are reachable and healthy.
    # Arguments: None.
    # Returns: 0 if all checks succeed.
    echo "[INFO] Verifying installed tools..."
    docker --version
    kubectl version --client
    k3d version
    ${SUDO} docker info >/dev/null
    echo "[INFO] Installation checks passed."
}

main() {
    # Purpose: Orchestrate environment preparation and CLI tool installation.
    # Arguments: None.
    # Returns: 0 on success.
    require_privileges
    install_docker
    install_kubectl
    install_k3d
    verify_installation
}

main "$@"
