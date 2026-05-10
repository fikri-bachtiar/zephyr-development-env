# Zephyr Development Environment

A Docker-based development environment for building [Zephyr RTOS](https://zephyrproject.org/) applications targeting any supported board or architecture.

| Component | Version |
|---|---|
| Base OS | Debian 12 "Bookworm" |
| Zephyr RTOS | 4.4.0 |
| Zephyr SDK | 1.0.1 (all architectures) |
| West | 1.5.0 |
| MCUboot | 2.4.0-rc1 |
| code-server | 4.114.1 |

The SDK ships GNU toolchains for every architecture Zephyr supports: ARM, AArch64, ARC, MIPS, NIOS2, RISC-V, SPARC, x86, and all Xtensa variants (Espressif, Intel, NXP, etc.).

You have a few options for using this development environment:

1. (Default) The container runs *code-server* so that you can connect to `localhost:8800` via a browser to get a pre-made VS Code instance.
2. Run the image and connect using the [Dev Containers extension](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-containers) in your local VS Code.
3. Override the image's *entrypoint* to get an interactive shell to run editing programs (e.g. `vim`, `mcedit`) and build commands (e.g. `west build`).

## Prerequisites

Install the following on your host machine:

* (Windows) [WSL 2](https://learn.microsoft.com/en-us/windows/wsl/install)
* [Docker Desktop](https://www.docker.com/products/docker-desktop/)

## Getting Started

### Build the Image

From this directory, build the image (this will take some time):

```sh
docker build -t env-zephyr .
```

> **NOTE**: If you see an `Unsupported architecture` error, you may need to set the CPU architecture manually. Add `--build-arg TARGETARCH=amd64` (or `arm64`, depending on your CPU) to your `docker build` command.

### Run the Container

Run the image in *VS Code Server* mode. This mounts the local *workspace/* directory into the container and exposes ports 3333 (OpenOCD), 2222 (SSH), and 8800 (code-server).

Linux/macOS:

```sh
docker run --rm -it -p 3333:3333 -p 2222:22 -p 8800:8800 -v "$(pwd)"/workspace:/workspace -w /workspace env-zephyr
```

Windows (PowerShell):

```bat
docker run --rm -it -p 3333:3333 -p 2222:22 -p 8800:8800 -v "${PWD}\workspace:/workspace" -w /workspace env-zephyr
```

Add `--entrypoint /bin/bash` to start an interactive shell instead of launching code-server.

### Connect to the Container

#### Option 1: Browser

Open a browser and navigate to http://localhost:8800/.

> **Important!** Take note of the two directories in your VS Code instance:
> * ***/workspace*** is the shared directory between your host and container.
> * ***/opt/toolchains/zephyr*** is the Zephyr RTOS source code. It is for reference only and should not be modified.

#### Option 2: VS Code Dev Containers

Install the [Dev Containers](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-containers) extension in your local VS Code.

Open the command palette (Ctrl+Shift+P) and run **Dev Containers: Attach to Running Container**. Select the running *env-zephyr* container. A new VS Code window will open.

Go to **File > Open Workspace from File..** and select **/zephyr.code-workspace** when prompted. This configures the workspace with */workspace* (shared with host), */opt/toolchains/zephyr*, and */opt/toolchains/modules*.

#### Option 3: VS Code SSH

Install the [Remote - SSH](https://marketplace.visualstudio.com/items?itemName=ms-vscode-remote.remote-ssh) extension in your local VS Code.

Create a new SSH connection to **root@localhost:2222** and log in with the password set in the Dockerfile (default: `zephyr`). Go to **File > Open Workspace from File..** and select **/zephyr.code-workspace** when prompted.

> **Note**: The container is intended for local development only. Do not expose ports 22 or 8800 publicly without hardening the SSH and code-server configuration.

### Recommended Extensions

The *zephyr.code-workspace* file will automatically recommend these extensions:

* [C/C++](https://marketplace.visualstudio.com/items?itemName=ms-vscode.cpptools)
* [CMake Tools](https://marketplace.visualstudio.com/items?itemName=ms-vscode.cmake-tools)
* [nRF DeviceTree](https://marketplace.visualstudio.com/items?itemName=nordic-semiconductor.nrf-devicetree)
* [Microsoft Hex Editor](https://marketplace.visualstudio.com/items?itemName=ms-vscode.hexeditor)

### Build an Application

Open a terminal inside the container and run `west build`. Substitute your target board identifier from the [Zephyr boards list](https://docs.zephyrproject.org/latest/boards/index.html).

```sh
cd apps/<your-app>
west build -p always -b <board>
```

The compiled binaries are placed in `build/zephyr/` within the application directory. Flash using your board's standard flashing tool (e.g. `west flash`, `esptool`, `openocd`, or copying a UF2 file).

> **Important!** Run flashing commands from your **host OS**, not from within the Docker container.

## License

All software in this repository, unless otherwise noted, is licensed under the [Apache-2.0](https://www.apache.org/licenses/LICENSE-2.0) license.