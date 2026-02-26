.PHONY: install uninstall clean help

# Installation paths
CNI_BIN_DIR := /opt/cni/bin
CNI_CONF_DIR := /etc/cni/net.d

# Source files
CNI_PLUGIN := pkg/ovs-simple-cni
CNI_CONFIG := pkg/ovs-simple-cni.conflist

# Target files
INSTALLED_PLUGIN := $(CNI_BIN_DIR)/ovs-simple-cni
INSTALLED_CONFIG := $(CNI_CONF_DIR)/10-ovs-simple.conflist

help:
	@echo "Available targets:"
	@echo "  install    - Install the CNI plugin and configuration"
	@echo "  uninstall  - Remove the CNI plugin and configuration"
	@echo "  clean      - Clean up any temporary files"
	@echo "  help       - Display this help message"

install: $(INSTALLED_PLUGIN) $(INSTALLED_CONFIG)
	@echo "Installation complete!"
	@echo "Plugin installed at: $(INSTALLED_PLUGIN)"
	@echo "Config installed at: $(INSTALLED_CONFIG)"

$(INSTALLED_PLUGIN): $(CNI_PLUGIN)
	@echo "Installing CNI plugin..."
	@mkdir -p $(CNI_BIN_DIR)
	install -m 0755 $(CNI_PLUGIN) $(INSTALLED_PLUGIN)
	@echo "✓ Plugin installed"

$(INSTALLED_CONFIG): $(CNI_CONFIG)
	@echo "Installing CNI configuration..."
	@mkdir -p $(CNI_CONF_DIR)
	install -m 0644 $(CNI_CONFIG) $(INSTALLED_CONFIG)
	@echo "✓ Configuration installed"

uninstall:
	@echo "Uninstalling CNI plugin and configuration..."
	@rm -f $(INSTALLED_PLUGIN)
	@echo "✓ Removed $(INSTALLED_PLUGIN)"
	@rm -f $(INSTALLED_CONFIG)
	@echo "✓ Removed $(INSTALLED_CONFIG)"
	@echo "Uninstallation complete!"

clean:
	@echo "Nothing to clean (no build artifacts)"
