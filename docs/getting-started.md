# Getting Started with OVS Simple CNI

This guide will help you install and test the OVS Simple CNI plugin.

## Prerequisites

Before you begin, ensure you have the following installed:

- **Open vSwitch (OVS)**: The plugin requires OVS to create and manage virtual bridges
- **iproute2**: For network namespace and interface management
- **jq**: For JSON parsing in the CNI plugin
- **CNI plugins**: Specifically the `host-local` IPAM plugin

### Install Prerequisites on Ubuntu/Debian

```bash
sudo apt-get update
sudo apt-get install -y openvswitch-switch iproute2 jq

# Install CNI plugins (includes host-local IPAM)
CNI_VERSION="v1.9.0"
mkdir -p /opt/cni/bin
curl -L "https://github.com/containernetworking/plugins/releases/download/${CNI_VERSION}/cni-plugins-linux-amd64-${CNI_VERSION}.tgz" | sudo tar -C /opt/cni/bin -xz
```

### Install Prerequisites on RHEL/CentOS/Fedora

```bash
sudo dnf install -y openvswitch iproute jq

# Install CNI plugins
CNI_VERSION="v1.4.0"
mkdir -p /opt/cni/bin
curl -L "https://github.com/containernetworking/plugins/releases/download/${CNI_VERSION}/cni-plugins-linux-amd64-${CNI_VERSION}.tgz" | sudo tar -C /opt/cni/bin -xz
```

## Installation

Clone the repository and install the plugin:

```bash
# Clone the repository
git clone <repository-url>
cd ovs-simple-cni

# Install the plugin and configuration
sudo make install
```

This will install:
- Plugin binary: `/opt/cni/bin/ovs-simple-cni`
- Configuration: `/etc/cni/net.d/10-ovs-simple.conflist`

**Note:** This guide focuses on manual testing with network namespaces. For using this plugin with container runtimes like nerdctl/containerd, see [docs/docker-nerdctl.md](docker-nerdctl.md).

## Manual Testing

Follow these steps to manually test the CNI plugin:

### 1. Create a Network Namespace

```bash
# Create a new network namespace
sudo ip netns add test-ns
```

### 2. Create OVS Bridge

```bash
# Create the OVS bridge (must match the bridge name in configuration)
sudo ovs-vsctl add-br ovs-br0

# Note: The plugin will automatically assign the gateway IP (10.50.0.1/16) to the bridge
# during the first ADD operation

# Optional: Enable IP forwarding for connectivity to external networks
sudo sysctl -w net.ipv4.ip_forward=1

# Optional: Set up NAT for external connectivity
# First, identify your internet-facing interface:
ip route | grep default

# The interface after "dev" is your internet-facing interface (e.g., eth0, ens33, wlan0, etc.)
# Replace 'INTERNET_IFACE' below with your actual interface name
INTERNET_IFACE=$(ip route | grep default | awk '{print $5}')
sudo iptables -t nat -A POSTROUTING -s 10.50.0.0/16 ! -o ovs-br0 -j MASQUERADE

# Alternatively, if you want to specify the outgoing interface explicitly:
# sudo iptables -t nat -A POSTROUTING -s 10.50.0.0/16 -o $INTERNET_IFACE -j MASQUERADE
```

### 3. Run ADD Command

Connect the namespace to the bridge and allocate an IP address:

```bash
cat <<EOF | sudo CNI_COMMAND=ADD CNI_CONTAINERID=test-container-001 CNI_NETNS=/var/run/netns/test-ns CNI_IFNAME=eth0 CNI_PATH=/opt/cni/bin /opt/cni/bin/ovs-simple-cni
{
    "cniVersion": "1.0.0",
    "name": "ovs-network",
    "type": "ovs-simple-cni",
    "bridge": "ovs-br0",
    "ipam": {
        "type": "host-local",
        "subnet": "10.50.0.0/16",
        "routes": [
            { "dst": "0.0.0.0/0" }
        ]
    }
}
EOF
```

The command should return a JSON result with:
- Allocated IP address
- Interface details
- Gateway information

### 4. Verify the Setup

#### Check the interface inside the namespace:

```bash
# List network interfaces in the namespace
sudo ip netns exec test-ns ip link show

# Check IP address assignment
sudo ip netns exec test-ns ip addr show eth0

# Check routing table
sudo ip netns exec test-ns ip route
```

You should see:
- An `eth0` interface with status `UP`
- An IP address from the `10.50.0.0/16` subnet
- A default route via the gateway

#### Check the veth pair on the host:

```bash
# List veth interfaces (look for veth* interfaces)
ip link | grep veth
```

#### Check the OVS bridge configuration:

```bash
# Show OVS bridge details
sudo ovs-vsctl show

# List ports on the bridge
sudo ovs-vsctl list-ports ovs-br0
```

You should see the host-side veth interface attached to the bridge.

#### Test connectivity (if bridge has connectivity):

```bash
# Ping the gateway from inside the namespace
sudo ip netns exec test-ns ping -c 3 10.50.0.1

# Ping an external IP (if NAT/routing is configured)
sudo ip netns exec test-ns ping -c 3 8.8.8.8
```

### 4a. Static IP Assignment (Optional)

You can assign a specific IP address instead of using dynamic IPAM by setting the `CNI_ARGS` environment variable with `IP=<address>`:

```bash
# Create a second namespace for static IP testing
sudo ip netns add test-static

# Run ADD with a static IP
cat <<EOF | sudo CNI_COMMAND=ADD CNI_CONTAINERID=test-static-001 CNI_NETNS=/var/run/netns/test-static CNI_IFNAME=eth0 CNI_ARGS="IP=10.50.1.100" CNI_PATH=/opt/cni/bin /opt/cni/bin/ovs-simple-cni
{
    "cniVersion": "1.0.0",
    "name": "ovs-network",
    "type": "ovs-simple-cni",
    "bridge": "ovs-br0",
    "ipam": {
        "type": "host-local",
        "subnet": "10.50.0.0/16",
        "gateway": "10.50.0.1",
        "routes": [
            { "dst": "0.0.0.0/0" }
        ]
    }
}
EOF

# Verify the static IP
sudo ip netns exec test-static ip addr show eth0
# Should show: inet 10.50.1.100/16

# Test connectivity
sudo ip netns exec test-static ping -c 3 10.50.0.1

# Clean up when done
cat <<EOF | sudo CNI_COMMAND=DEL CNI_CONTAINERID=test-static-001 CNI_NETNS=/var/run/netns/test-static CNI_IFNAME=eth0 CNI_ARGS="IP=10.50.1.100" CNI_PATH=/opt/cni/bin /opt/cni/bin/ovs-simple-cni
{
    "cniVersion": "1.0.0",
    "name": "ovs-network",
    "type": "ovs-simple-cni",
    "bridge": "ovs-br0",
    "ipam": {
        "type": "host-local",
        "subnet": "10.50.0.0/16",
        "gateway": "10.50.0.1",
        "routes": [
            { "dst": "0.0.0.0/0" }
        ]
    }
}
EOF
sudo ip netns del test-static
```

### 4b. Custom Interface Name (Optional)

You can specify a custom interface name inside the container using `CNI_ARGS` with `IF=<name>` or `IFNAME=<name>`:

```bash
# Create a namespace with a custom interface name
sudo ip netns add test-custom

# Run ADD with a custom interface name
cat <<EOF | sudo CNI_COMMAND=ADD CNI_CONTAINERID=test-custom-001 CNI_NETNS=/var/run/netns/test-custom CNI_IFNAME=eth0 CNI_ARGS="IF=mynet0;IP=10.50.2.50" CNI_PATH=/opt/cni/bin /opt/cni/bin/ovs-simple-cni
{
    "cniVersion": "1.0.0",
    "name": "ovs-network",
    "type": "ovs-simple-cni",
    "bridge": "ovs-br0",
    "ipam": {
        "type": "host-local",
        "subnet": "10.50.0.0/16",
        "gateway": "10.50.0.1",
        "routes": [
            { "dst": "0.0.0.0/0" }
        ]
    }
}
EOF

# Verify the custom interface name
sudo ip netns exec test-custom ip addr show mynet0
# Should show: mynet0 interface instead of eth0

# Clean up
cat <<EOF | sudo CNI_COMMAND=DEL CNI_CONTAINERID=test-custom-001 CNI_NETNS=/var/run/netns/test-custom CNI_IFNAME=eth0 CNI_ARGS="IF=mynet0;IP=10.50.2.50" CNI_PATH=/opt/cni/bin /opt/cni/bin/ovs-simple-cni
{
    "cniVersion": "1.0.0",
    "name": "ovs-network",
    "type": "ovs-simple-cni",
    "bridge": "ovs-br0",
    "ipam": {
        "type": "host-local",
        "subnet": "10.50.0.0/16",
        "gateway": "10.50.0.1",
        "routes": [
            { "dst": "0.0.0.0/0" }
        ]
    }
}
EOF
sudo ip netns del test-custom
```

**Note:**
- When using static IPs, ensure the IP is within the configured subnet and doesn't conflict with IPs allocated by the IPAM plugin.
- Custom interface names support alphanumeric characters, hyphens, and underscores.
- You can combine multiple CNI_ARGS parameters using semicolons: `CNI_ARGS="IF=mynet0;IP=10.50.0.123"`

### 5. Run CHECK Command (Optional)

Verify the network configuration is still valid:

```bash
cat <<EOF | sudo CNI_COMMAND=CHECK CNI_CONTAINERID=test-container-001 CNI_NETNS=/var/run/netns/test-ns CNI_IFNAME=eth0 CNI_PATH=/opt/cni/bin /opt/cni/bin/ovs-simple-cni
{
    "cniVersion": "1.0.0",
    "name": "ovs-network",
    "type": "ovs-simple-cni",
    "bridge": "ovs-br0",
    "ipam": {
        "type": "host-local",
        "subnet": "10.50.0.0/16",
        "routes": [
            { "dst": "0.0.0.0/0" }
        ]
    }
}
EOF
```

A successful check returns exit code 0 with no output.

### 6. Run DEL Command

Remove the network configuration and clean up resources:

```bash
cat <<EOF | sudo CNI_COMMAND=DEL CNI_CONTAINERID=test-container-001 CNI_NETNS=/var/run/netns/test-ns CNI_IFNAME=eth0 CNI_PATH=/opt/cni/bin /opt/cni/bin/ovs-simple-cni
{
    "cniVersion": "1.0.0",
    "name": "ovs-network",
    "type": "ovs-simple-cni",
    "bridge": "ovs-br0",
    "ipam": {
        "type": "host-local",
        "subnet": "10.50.0.0/16",
        "routes": [
            { "dst": "0.0.0.0/0" }
        ]
    }
}
EOF
```

The command should return an empty JSON object: `{}`

### 7. Verify Cleanup

#### Check that the interface was removed from the namespace:

```bash
# Should not show eth0 anymore
sudo ip netns exec test-ns ip link show
```

#### Check that the port was removed from the OVS bridge:

```bash
# The veth port should be gone
sudo ovs-vsctl show
sudo ovs-vsctl list-ports ovs-br0
```

### 8. Clean Up Test Environment

```bash
# Remove NAT rule (if you added it)
# Note: This removes the rule based on the source subnet, regardless of interface
sudo iptables -t nat -D POSTROUTING -s 10.50.0.0/16 ! -o ovs-br0 -j MASQUERADE

# Delete the OVS bridge (this also removes the IP address)
sudo ovs-vsctl del-br ovs-br0

# Delete the network namespace
sudo ip netns del test-ns
```

## Testing with Multiple Containers

You can test multiple containers by creating multiple namespaces:

```bash
# Create OVS bridge (plugin will auto-configure the gateway IP)
sudo ovs-vsctl add-br ovs-br0
sudo sysctl -w net.ipv4.ip_forward=1

# Create first container
sudo ip netns add container1
cat <<EOF | sudo CNI_COMMAND=ADD CNI_CONTAINERID=container1 CNI_NETNS=/var/run/netns/container1 CNI_IFNAME=eth0 CNI_PATH=/opt/cni/bin /opt/cni/bin/ovs-simple-cni
{
    "cniVersion": "1.0.0",
    "name": "ovs-network",
    "type": "ovs-simple-cni",
    "bridge": "ovs-br0",
    "ipam": {
        "type": "host-local",
        "subnet": "10.50.0.0/16",
        "routes": [{ "dst": "0.0.0.0/0" }]
    }
}
EOF

# Create second container
sudo ip netns add container2
cat <<EOF | sudo CNI_COMMAND=ADD CNI_CONTAINERID=container2 CNI_NETNS=/var/run/netns/container2 CNI_IFNAME=eth0 CNI_PATH=/opt/cni/bin /opt/cni/bin/ovs-simple-cni
{
    "cniVersion": "1.0.0",
    "name": "ovs-network",
    "type": "ovs-simple-cni",
    "bridge": "ovs-br0",
    "ipam": {
        "type": "host-local",
        "subnet": "10.50.0.0/16",
        "routes": [{ "dst": "0.0.0.0/0" }]
    }
}
EOF

# Test connectivity between containers
# Get IP of container2
CONTAINER2_IP=$(sudo ip netns exec container2 ip -4 addr show eth0 | grep -oP '(?<=inet\s)\d+(\.\d+){3}')

# Ping from container1 to container2
sudo ip netns exec container1 ping -c 3 $CONTAINER2_IP
```

## Using with Container Runtimes

Once installed, the plugin can be used with container runtimes that support CNI:

### With nerdctl (containerd)

See the dedicated tutorial: [docs/docker-nerdctl.md](docker-nerdctl.md)

### With containerd

The plugin will be automatically discovered if the configuration exists in `/etc/cni/net.d/`.

### With CRI-O

CRI-O will use the CNI configuration automatically if properly configured.

### With Podman

Podman can use CNI configurations from `/etc/cni/net.d/`:

```bash
# The ovs-network will be available as a network
podman network ls
```

## Troubleshooting

### Connectivity Issues

If you're getting "Destination Host Unreachable" errors:

1. **Check if the bridge has the gateway IP assigned:**
   ```bash
   sudo ip addr show ovs-br0
   ```
   You should see `10.50.0.1/16` assigned to the bridge (automatically configured by the plugin).

2. **Verify the bridge is up:**
   ```bash
   ip link show ovs-br0
   ```
   Should show `state UP` or `state UNKNOWN` (which is normal for OVS bridges).

3. **Check if IP forwarding is enabled:**
   ```bash
   cat /proc/sys/net/ipv4/ip_forward
   ```
   Should return `1`. If not, enable it:
   ```bash
   sudo sysctl -w net.ipv4.ip_forward=1
   ```

4. **For external connectivity, check NAT rules:**
   ```bash
   sudo iptables -t nat -L POSTROUTING -n -v
   ```
   You should see a MASQUERADE rule for `10.50.0.0/16`.

5. **Verify the container can reach the gateway:**
   ```bash
   sudo ip netns exec test-ns ping -c 3 10.50.0.1
   ```

6. **Check your network interfaces:**
   ```bash
   # List all network interfaces
   ip link show

   # Find your default route and internet-facing interface
   ip route | grep default
   ```

7. **Test external connectivity step by step:**
   ```bash
   # First, test gateway
   sudo ip netns exec test-ns ping -c 3 10.50.0.1

   # Then test host connectivity (if host has internet)
   ping -c 3 8.8.8.8

   # Finally test from namespace
   sudo ip netns exec test-ns ping -c 3 8.8.8.8
   ```

### Check plugin version

```bash
echo '{}' | CNI_COMMAND=VERSION /opt/cni/bin/ovs-simple-cni
```

Expected output:
```json
{"cniVersion": "1.0.0", "supportedVersions": ["0.4.0", "1.0.0"]}
```

### Check OVS service status

```bash
sudo systemctl status openvswitch-switch  # Ubuntu/Debian
sudo systemctl status openvswitch         # RHEL/CentOS/Fedora
```

### View IPAM allocations

```bash
# Check allocated IPs
sudo cat /var/lib/cni/networks/ovs-network/*
```

### Enable debug logging

Add debug output to the plugin by checking stderr:

```bash
cat <<EOF | sudo CNI_COMMAND=ADD ... /opt/cni/bin/ovs-simple-cni 2>&1 | tee /tmp/cni-debug.log
...
EOF
```

## Uninstallation

To remove the plugin:

```bash
cd ovs-simple-cni
sudo make uninstall
```

## Next Steps

- Review the [README](../README.md) for more information about the plugin
- Check the [configuration file](../pkg/ovs-simple-cni.conf) to customize network settings
- Explore OVS features like VLANs, QoS, and flow rules
