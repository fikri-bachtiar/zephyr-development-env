# Zephyr development image — all boards/architectures
#
# Base:        Debian 12 "Bookworm" (LTS until June 2028)
# Zephyr RTOS: 3.7.x  (LTS release, supported until July 2029)
# Zephyr SDK:  1.0.1  (GNU bundle, all architectures)
# References:
#   https://docs.zephyrproject.org/latest/develop/getting_started/index.html
#   https://github.com/zephyrproject-rtos/zephyr/wiki/Release-Management

# ─── Build Arguments ────────────────────────────────────────────────────────
# Debian 12 "Bookworm" — current LTS, security support until June 2028
ARG DEBIAN_VERSION=bookworm-slim

# Zephyr 3.7 LTS — latest LTS branch (supported until July 2029).
# Pin to the latest point release tag; bump to 3.7.x as patches land.
ARG ZEPHYR_RTOS_VERSION=3.7.2

# Zephyr SDK 1.0.1 — latest SDK, ships GNU toolchains for ALL architectures:
#   arm, aarch64, arc, arc64, mips, nios2, riscv, sparc, x86, xtensa variants
#   https://github.com/zephyrproject-rtos/sdk-ng/releases/tag/v1.0.1
ARG ZEPHYR_SDK_VERSION=1.0.1

# code-server (browser VS Code) — v4.114.1 is the latest release (2026-04-06)
ARG VS_CODE_SERVER_VERSION=4.114.1
ARG VS_CODE_SERVER_PORT=8800

# VS Code extension versions
ARG VS_CODE_EXT_CPPTOOLS_VERSION=1.22.10
ARG VS_CODE_EXT_HEX_EDITOR_VERSION=1.11.1
ARG VS_CODE_EXT_CMAKETOOLS_VERSION=1.19.52
ARG VS_CODE_EXT_NRF_DEVICETREE_VERSION=2024.9.26

ARG WGET_ARGS="-q --show-progress --progress=bar:force:noscroll"
ARG VIRTUAL_ENV=/opt/venv
ARG PASSWORD="zephyr"

# ─── Base Image ─────────────────────────────────────────────────────────────
FROM debian:${DEBIAN_VERSION}

# Re-declare ARGs after FROM (Docker scope rule)
ARG PASSWORD
ARG ZEPHYR_RTOS_VERSION
ARG ZEPHYR_SDK_VERSION
ARG VS_CODE_SERVER_VERSION
ARG VS_CODE_SERVER_PORT
ARG VS_CODE_EXT_CPPTOOLS_VERSION
ARG VS_CODE_EXT_HEX_EDITOR_VERSION
ARG VS_CODE_EXT_CMAKETOOLS_VERSION
ARG VS_CODE_EXT_NRF_DEVICETREE_VERSION
ARG WGET_ARGS
ARG VIRTUAL_ENV
ARG TARGETARCH

SHELL ["/bin/bash", "-c"]

# Only amd64 and arm64 host platforms are supported by the Zephyr SDK
RUN if [ "$TARGETARCH" = "amd64" ] || [ "$TARGETARCH" = "arm64" ]; then \
        echo "Architecture $TARGETARCH is supported."; \
    else \
        echo "Unsupported host architecture: $TARGETARCH"; exit 1; \
    fi

ENV DEBIAN_FRONTEND=noninteractive

# ─── System Dependencies ─────────────────────────────────────────────────────
# Matches the official Zephyr Getting Started Guide for Debian/Ubuntu:
#   apt install git cmake ninja-build gperf ccache dfu-util \
#               device-tree-compiler wget python3-dev python3-venv \
#               xz-utils file make gcc gcc-multilib g++-multilib \
#               libsdl2-dev libmagic1
# gcc-multilib / g++-multilib are skipped on arm64 (unavailable on AArch64).
RUN apt-get -y update && \
    apt-get install --no-install-recommends -y \
        ca-certificates \
        file \
        locales \
        git \
        build-essential \
        cmake \
        ninja-build \
        gperf \
        ccache \
        dfu-util \
        device-tree-compiler \
        wget \
        curl \
        python3-dev \
        python3-pip \
        python3-setuptools \
        python3-tk \
        python3-venv \
        python3-wheel \
        xz-utils \
        make \
        libsdl2-dev \
        libmagic1 \
        dos2unix \
        vim \
        nano \
        mc \
        openssh-server \
        $([ "$TARGETARCH" = "amd64" ] && echo "gcc-multilib g++-multilib" || true) && \
    apt-get clean -y && \
    apt-get autoremove --purge -y && \
    rm -rf /var/lib/apt/lists/*

# ─── Root Password & SSH ─────────────────────────────────────────────────────
# NOTE: intended for local development only — do not expose port 22 publicly.
RUN echo "root:${PASSWORD}" | chpasswd

RUN mkdir -p /var/run/sshd && chmod 0755 /var/run/sshd && \
    sed -i 's/#PermitRootLogin prohibit-password/PermitRootLogin yes/' /etc/ssh/sshd_config && \
    sed -i 's/#PasswordAuthentication yes/PasswordAuthentication yes/' /etc/ssh/sshd_config

EXPOSE 22

# ─── Python Virtual Environment ──────────────────────────────────────────────
ENV VIRTUAL_ENV=${VIRTUAL_ENV}
RUN python3 -m venv ${VIRTUAL_ENV}
ENV PATH="${VIRTUAL_ENV}/bin:$PATH"

# Install west (Zephyr's meta-tool)
RUN pip install --no-cache-dir west

# ─── Zephyr RTOS (LTS 3.7.x) ─────────────────────────────────────────────────
# Checkout the LTS tag directly; no commit-hash workaround needed for 3.7.
ENV ZEPHYR_RTOS_VERSION=${ZEPHYR_RTOS_VERSION}

RUN mkdir -p /opt/toolchains && \
    cd /opt/toolchains && \
    git clone --depth 1 --branch v${ZEPHYR_RTOS_VERSION} \
        https://github.com/zephyrproject-rtos/zephyr.git && \
    cd zephyr && \
    pip install --no-cache-dir -r scripts/requirements-base.txt

# Initialise west workspace and fetch all declared modules
RUN cd /opt/toolchains && \
    west init -l zephyr && \
    west update --narrow -o=--depth=1

# Export the Zephyr CMake package so builds can locate it automatically
RUN cd /opt/toolchains/zephyr && \
    west zephyr-export

# Install remaining Python dependencies
RUN cd /opt/toolchains/zephyr && \
    pip install --no-cache-dir -r scripts/requirements.txt

# ─── Zephyr SDK 1.0.1 (GNU bundle — ALL architectures) ───────────────────────
# The GNU bundle includes toolchains for every architecture Zephyr supports:
#   arm-zephyr-eabi, aarch64-zephyr-elf, arc-zephyr-elf, arc64-zephyr-elf,
#   mips-zephyr-elf, nios2-zephyr-elf, riscv64-zephyr-elf, sparc-zephyr-elf,
#   x86_64-zephyr-elf, xtensa-* (espressif, intel, nxp, etc.)
ENV ZEPHYR_SDK_VERSION=${ZEPHYR_SDK_VERSION}
ENV ZEPHYR_SDK_INSTALL_DIR=/opt/toolchains/zephyr-sdk-${ZEPHYR_SDK_VERSION}

# Download full SDK bundle (all toolchains), extract, and run setup
RUN if [ "$TARGETARCH" = "amd64" ]; then SDK_ARCH="x86_64"; else SDK_ARCH="aarch64"; fi && \
    cd /opt/toolchains && \
    wget ${WGET_ARGS} \
        https://github.com/zephyrproject-rtos/sdk-ng/releases/download/v${ZEPHYR_SDK_VERSION}/zephyr-sdk-${ZEPHYR_SDK_VERSION}_linux-${SDK_ARCH}_gnu.tar.xz && \
    tar xf zephyr-sdk-${ZEPHYR_SDK_VERSION}_linux-${SDK_ARCH}_gnu.tar.xz && \
    rm zephyr-sdk-${ZEPHYR_SDK_VERSION}_linux-${SDK_ARCH}_gnu.tar.xz

# Install host tools (QEMU, OpenOCD, etc.) and register CMake packages
RUN if [ "$TARGETARCH" = "amd64" ]; then SDK_ARCH="x86_64"; else SDK_ARCH="aarch64"; fi && \
    cd ${ZEPHYR_SDK_INSTALL_DIR} && \
    bash setup.sh -c && \
    wget ${WGET_ARGS} \
        https://github.com/zephyrproject-rtos/sdk-ng/releases/download/v${ZEPHYR_SDK_VERSION}/hosttools_linux-${SDK_ARCH}.tar.xz && \
    tar xf hosttools_linux-${SDK_ARCH}.tar.xz && \
    rm hosttools_linux-${SDK_ARCH}.tar.xz && \
    bash zephyr-sdk-${SDK_ARCH}-hosttools-standalone-*.sh -y -d .

# ─── VS Code Server (browser IDE) ────────────────────────────────────────────
ENV VS_CODE_SERVER_VERSION=${VS_CODE_SERVER_VERSION}
ENV VS_CODE_SERVER_PORT=${VS_CODE_SERVER_PORT}

RUN cd /tmp && \
    wget ${WGET_ARGS} https://code-server.dev/install.sh && \
    chmod +x install.sh && \
    bash install.sh --version ${VS_CODE_SERVER_VERSION} && \
    rm install.sh

# Download VS Code extensions as .vsix (code-server marketplace can be unreliable)
RUN cd /tmp && \
    if [ "$TARGETARCH" = "amd64" ]; then \
        wget ${WGET_ARGS} \
            https://github.com/microsoft/vscode-cpptools/releases/download/v${VS_CODE_EXT_CPPTOOLS_VERSION}/cpptools-linux-x64.vsix \
            -O cpptools.vsix; \
    elif [ "$TARGETARCH" = "arm64" ]; then \
        wget ${WGET_ARGS} \
            https://github.com/microsoft/vscode-cpptools/releases/download/v${VS_CODE_EXT_CPPTOOLS_VERSION}/cpptools-linux-arm64.vsix \
            -O cpptools.vsix; \
    fi && \
    wget ${WGET_ARGS} \
        https://github.com/microsoft/vscode-cmake-tools/releases/download/v${VS_CODE_EXT_CMAKETOOLS_VERSION}/cmake-tools.vsix \
        -O cmake-tools.vsix && \
    wget --compression=gzip ${WGET_ARGS} \
        "https://marketplace.visualstudio.com/_apis/public/gallery/publishers/ms-vscode/vsextensions/hexeditor/${VS_CODE_EXT_HEX_EDITOR_VERSION}/vspackage" \
        -O hexeditor.vsix && \
    wget --compression=gzip \
        "https://marketplace.visualstudio.com/_apis/public/gallery/publishers/nordic-semiconductor/vsextensions/nrf-devicetree/${VS_CODE_EXT_NRF_DEVICETREE_VERSION}/vspackage" \
        -O nordic-semiconductor.nrf-devicetree.vsix

RUN cd /tmp && \
    code-server --install-extension cpptools.vsix && \
    code-server --install-extension cmake-tools.vsix && \
    code-server --install-extension hexeditor.vsix && \
    code-server --install-extension nordic-semiconductor.nrf-devicetree.vsix && \
    rm cpptools.vsix cmake-tools.vsix hexeditor.vsix nordic-semiconductor.nrf-devicetree.vsix

# Copy workspace configuration
COPY scripts/zephyr.code-workspace /zephyr.code-workspace

# ─── Locale (required by menuconfig / kconfig tools) ─────────────────────────
RUN sed -i '/^#.*en_US.UTF-8/s/^#//' /etc/locale.gen && \
    locale-gen en_US.UTF-8 && \
    update-locale LANG=en_US.UTF-8 LC_ALL=en_US.UTF-8

ENV LANG=en_US.UTF-8
ENV LC_ALL=en_US.UTF-8

# Midnight Commander dark theme
ENV MC_SKIN=dark

# ─── Shell Environment ────────────────────────────────────────────────────────
# Activate venv and Zephyr env for interactive shells.
# Non-interactive callers should use the ENTRYPOINT wrapper instead.
RUN echo "source ${VIRTUAL_ENV}/bin/activate" >> /root/.bashrc && \
    echo "source /opt/toolchains/zephyr/zephyr-env.sh" >> /root/.bashrc

# ─── Workspace Directory ──────────────────────────────────────────────────────
RUN mkdir -p /workspace
WORKDIR /workspace

# ─── Entrypoint ───────────────────────────────────────────────────────────────
COPY scripts/entrypoint.sh /entrypoint.sh
RUN chmod +x /entrypoint.sh && dos2unix /entrypoint.sh
ENTRYPOINT ["/entrypoint.sh"]