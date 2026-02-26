# Using `ovs-simple-cni` with `nerdctl` (containerd)

This tutorial shows how to use this CNI plugin with `nerdctl` (rootful), and how to run the included compose example.

## Prerequisites

- `containerd` + `nerdctl` installed
- Open vSwitch installed and running
- CNI plugins installed (at least `host-local`)
- This plugin installed to `/opt/cni/bin/ovs-simple-cni` and a CNI config present in `/etc/cni/net.d/`

### Install nerdctl

Download the latest release from https://github.com/containerd/nerdctl/releases

**Option 1: Minimal (nerdctl binary only)**

Use this if you already have `containerd`, `runc`, and CNI plugins installed (e.g., from your distro's package manager).

⚠️ **Without CNI plugins, this OVS plugin won't work** (it depends on `/opt/cni/bin/host-local`).

```bash
# Download nerdctl (replace VERSION with the latest, e.g., 2.2.1)
VERSION="2.2.1"
wget https://github.com/containerd/nerdctl/releases/download/v${VERSION}/nerdctl-${VERSION}-linux-amd64.tar.gz

# Extract to /usr/local/bin
sudo tar Cxzvvf /usr/local/bin nerdctl-${VERSION}-linux-amd64.tar.gz

# Verify installation
nerdctl --version
```

**Option 2: Full bundle (includes containerd, runc, CNI plugins, BuildKit, and more)** ⭐ **Recommended**

Complete container runtime with everything you need:
- Container runtime (containerd + runc)
- **CNI plugins** (required for this OVS plugin)
- **BuildKit** (enables `nerdctl build`)
- Lazy pulling, image encryption, rootless mode support, and more

```bash
# Download nerdctl-full (replace VERSION with the latest, e.g., 2.2.1)
VERSION="2.2.1"
wget https://github.com/containerd/nerdctl/releases/download/v${VERSION}/nerdctl-full-${VERSION}-linux-amd64.tar.gz

# Extract to /usr/local
sudo tar Cxzvvf /usr/local nerdctl-full-${VERSION}-linux-amd64.tar.gz

# Enable and start containerd
sudo systemctl enable --now containerd

# Verify installation
nerdctl --version
containerd --version
```

### Install other prerequisites

On Ubuntu/Debian:

```bash
sudo apt-get update
sudo apt-get install -y openvswitch-switch iproute2 jq
```

**If using nerdctl minimal**, you also need CNI plugins:

```bash
# Install CNI plugins (includes host-local IPAM)
CNI_VERSION="1.9.0"
sudo mkdir -p /opt/cni/bin
curl -L "https://github.com/containernetworking/plugins/releases/download/v${CNI_VERSION}/cni-plugins-linux-amd64-v${CNI_VERSION}.tgz" | sudo tar -C /opt/cni/bin -xz
```

**Note:** The full bundle already includes CNI plugins, so skip this step if you used Option 2.

**Summary:**
- **Minimal**: Just the `nerdctl` CLI tool (you can't run containers, build images, or use networking without installing containerd, runc, CNI plugins separately)
- **Full**: Complete stack including containerd, runc, CNI plugins, BuildKit (for image builds), rootless mode support, lazy pulling, and more

## Install the plugin + config

From the repo root:

```bash
sudo make install
```

This installs:

- Plugin binary: `/opt/cni/bin/ovs-simple-cni`
- CNI config: `/etc/cni/net.d/10-ovs-simple.conflist`

Verify the plugin responds:

```bash
echo '{}' | sudo CNI_COMMAND=VERSION /opt/cni/bin/ovs-simple-cni
```

## Ensure OVS is running

```bash
sudo systemctl status openvswitch-switch
```

## Verify the CNI network is available

After `make install`, the `ovs-network` is immediately available to nerdctl because the CNI config file is in place:

```bash
# List available CNI networks
ls /etc/cni/net.d/

# You should see: 10-ovs-simple.conflist
```

**Note:** Unlike Docker networks, you don't need `nerdctl network create` for CNI networks. The network "exists" as soon as the config file is present in `/etc/cni/net.d/`. The actual OVS bridge (`ovs-br0`) and networking resources (veth pairs, IPs) are created **on-demand** when the first container attaches.

## Run a container with `nerdctl` on the CNI network

Use the network name from your CNI config (default in this repo: `ovs-network`):

Start a shell in an Alpine container on that network:

```bash
sudo nerdctl run --rm -it --net ovs-network alpine:3.19 sh
```

Inside the container, verify:

```sh
ip link show eth0
ip addr show eth0
ip route
ping -c 3 10.50.0.1
```

## Two containers on the same OVS network

Start two long-running containers:

```bash
sudo nerdctl run -d --name c1 --net ovs-network alpine:3.19 sleep 1d
sudo nerdctl run -d --name c2 --net ovs-network alpine:3.19 sleep 1d
```

Get `c2`’s IP and ping it from `c1`:

```bash
C2_IP=$(sudo nerdctl exec c2 sh -lc "ip -4 -o addr show eth0 | awk '{print \$4}' | cut -d/ -f1")
sudo nerdctl exec c1 ping -c 3 "$C2_IP"
```

Cleanup:

```bash
sudo nerdctl rm -f c1 c2
```

## Using the included compose example (`nerdctl compose`)

The compose file [examples/docker-compose.yml](../examples/docker-compose.yml) is set up to attach services to an **external** network named `ovs-network`. The `external: true` means compose expects the network to already exist (which it does, via the CNI config file installed by `make install`).

1) Make sure the CNI network config exists (installed earlier by `make install`):

```bash
ls -l /etc/cni/net.d/10-ovs-simple.conflist
```

2) Bring the stack up:

```bash
sudo nerdctl compose -f examples/docker-compose.yml up -d
```

3) Verify containers are running:

```bash
sudo nerdctl compose -f examples/docker-compose.yml ps
sudo nerdctl ps
```

4) Verify the web service:

```bash
curl -f http://localhost:8080
```

5) (Optional) exec into a container to check `eth0`:

```bash
WEB_ID=$(sudo nerdctl ps --format '{{.ID}} {{.Names}}' | awk '/web/ {print $1; exit}')
sudo nerdctl exec -it "$WEB_ID" sh
```

6) Tear down:

```bash
sudo nerdctl compose -f examples/docker-compose.yml down
```

## Troubleshooting

- If you see `RTNETLINK answers: File exists` on `ADD`:
  - Make sure you are actually using the updated installed binary at `/opt/cni/bin/ovs-simple-cni` (re-run `sudo make install`).
  - Check for stale links/ports from previous runs:
    ```bash
    ip link | grep -E 'veth|cni'
    sudo ovs-vsctl show
    ```
- For outbound internet from containers, you still need routing/NAT on the host (see [docs/getting-started.md](getting-started.md)).
