# ovs-simple-cni

A simple CNI (Container Network Interface) plugin that uses Open vSwitch for container networking.

## Features

- 🌉 **Open vSwitch Integration**: Creates and manages OVS bridges for container networking
- 🔌 **CNI 1.0.0 Compliant**: Implements the CNI specification for seamless integration with container runtimes
- 🎯 **Static IP Assignment**: Support for both dynamic (IPAM) and static IP address allocation
- 🐳 **Container Runtime Support**: Works with containerd/nerdctl, CRI-O, and other CNI-compatible runtimes
- 🔄 **Automatic Gateway Configuration**: Automatically assigns gateway IP to the OVS bridge
- 🛡️ **Collision-Proof Naming**: Uses hash-based interface naming to prevent veth name conflicts

## Quick Start

### Prerequisites

- Open vSwitch
- CNI plugins (includes `host-local` IPAM)
- `jq`, `iproute2`

### Installation

```bash
# Clone the repository
git clone <repository-url>
cd ovs-simple-cni

# Install the plugin and configuration
sudo make install
```

This installs:
- Plugin binary: `/opt/cni/bin/ovs-simple-cni`
- CNI config: `/etc/cni/net.d/10-ovs-simple.conflist`

### Usage

#### With nerdctl/containerd

```bash
# Run a container
sudo nerdctl run --rm -it --net ovs-network alpine:3.19 sh

# Run with static IP
sudo nerdctl run --rm -it --net ovs-network --ip 10.50.0.100 alpine:3.19 sh

# Use with docker-compose
sudo nerdctl compose -f examples/docker-compose.yml up -d
```

#### Manual Testing (netns)

```bash
# Create a network namespace
sudo ip netns add test-ns

# Run CNI ADD command
cat <<EOF | sudo CNI_COMMAND=ADD CNI_CONTAINERID=test-001 CNI_NETNS=/var/run/netns/test-ns CNI_IFNAME=eth0 CNI_PATH=/opt/cni/bin /opt/cni/bin/ovs-simple-cni
{
    "cniVersion": "1.0.0",
    "name": "ovs-network",
    "type": "ovs-simple-cni",
    "bridge": "ovs-br0",
    "ipam": {
        "type": "host-local",
        "subnet": "10.50.0.0/16",
        "gateway": "10.50.0.1"
    }
}
EOF

# Verify
sudo ip netns exec test-ns ip addr show eth0
```

## Documentation

- **[Getting Started](docs/getting-started.md)**: Manual testing with network namespaces, troubleshooting
- **[Docker/nerdctl Guide](docs/docker-nerdctl.md)**: Using the plugin with nerdctl and docker-compose

## Examples

- **[docker-compose.yml](examples/docker-compose.yml)**: Basic compose file with dynamic IP allocation
- **[docker-compose-static-ip.yml](examples/docker-compose-static-ip.yml)**: Compose file demonstrating static IP assignment

## Static IP Assignment

Assign specific IP addresses to containers using `CNI_ARGS` or nerdctl's `--ip` flag:

```bash
# With nerdctl
sudo nerdctl run -d --name web --net ovs-network --ip 10.50.0.100 nginx:alpine

# Manual CNI invocation
CNI_ARGS="IP=10.50.0.100" sudo CNI_COMMAND=ADD ...
```

See [docker-compose-static-ip.yml](examples/docker-compose-static-ip.yml) for compose examples.

## Debug Logging

The plugin supports optional debug logging to a file. To enable it, set `logFile` in the installed CNI config (`/etc/cni/net.d/10-ovs-simple.conflist`) under the `ovs-simple-cni` plugin object.

If you want to manage it from this repo, edit `pkg/ovs-simple-cni.conflist`, then reinstall:

```bash
sudo make install
```

Example (inside the `ovs-simple-cni` plugin object):

```json
{
  "type": "ovs-simple-cni",
  "bridge": "ovs-br0",
  "logFile": "/tmp/ovs-simple-cni.log",
  "ipam": {
    "type": "host-local",
    "subnet": "10.50.0.0/16",
    "gateway": "10.50.0.1"
  }
}
```

Then clear and follow the log:

```bash
sudo rm -f /tmp/ovs-simple-cni.log
sudo tail -f /tmp/ovs-simple-cni.log
```

In another terminal, run `nerdctl run ...` or `nerdctl compose up ...` to trigger CNI `ADD`/`DEL`.

## Network Configuration

Default configuration (`/etc/cni/net.d/10-ovs-simple.conflist`):

```json
{
  "cniVersion": "1.0.0",
  "name": "ovs-network",
  "plugins": [
    {
      "type": "ovs-simple-cni",
      "bridge": "ovs-br0",
      "ipam": {
        "type": "host-local",
        "subnet": "10.50.0.0/16",
        "gateway": "10.50.0.1"
      }
    }
  ]
}
```

## Requirements

- **Runtime**: Bash
- **Dependencies**:
  - Open vSwitch (`ovs-vsctl`)
  - iproute2 (`ip`, `nsenter`)
  - jq (JSON parsing)
  - CNI plugins (`host-local` for IPAM)

## Uninstallation

```bash
sudo make uninstall
```

## License

[Your License Here]

## Contributing

Contributions are welcome! Please open an issue or submit a pull request.
