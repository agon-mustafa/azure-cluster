terraform {
  required_version = ">= 1.5.0"
  required_providers {
    azurerm = {
      source  = "hashicorp/azurerm"
      version = "~> 3.100"
    }
  }
}

provider "azurerm" {
  features {}
}

# ----- Resource group -----
resource "azurerm_resource_group" "rg" {
  name     = "${var.prefix}-rg"
  location = var.location
  tags     = var.tags
}

# ----- Networking -----
resource "azurerm_virtual_network" "vnet" {
  name                = "${var.prefix}-vnet"
  resource_group_name = azurerm_resource_group.rg.name
  location            = azurerm_resource_group.rg.location
  address_space       = [var.vnet_cidr]
  tags                = var.tags
}

resource "azurerm_subnet" "subnet" {
  name                 = "${var.prefix}-subnet"
  resource_group_name  = azurerm_resource_group.rg.name
  virtual_network_name = azurerm_virtual_network.vnet.name
  address_prefixes     = [var.subnet_cidr]
}

# NSG: allow SSH from your IP; keep cluster ports VNet-internal
resource "azurerm_network_security_group" "nsg" {
  name                = "${var.prefix}-nsg"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  tags                = var.tags

  security_rule {
    name                       = "ssh-from-my-ip"
    priority                   = 100
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "22"
    source_address_prefixes    = [var.my_ip_cidr]
    destination_address_prefix = "*"
  }

  # Optional: let you talk to the API on masters directly from your Mac
  security_rule {
    name                       = "k8s-api-from-my-ip"
    priority                   = 110
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_range     = "6443"
    source_address_prefixes    = [var.my_ip_cidr]
    destination_address_prefix = "*"
  }

  # NodePort range (optional) — only inside VNet
  security_rule {
    name                       = "nodeport-from-vnet"
    priority                   = 120
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*"
    destination_port_ranges    = ["30000-32767"]
    source_address_prefix      = "VirtualNetwork"
    destination_address_prefix = "*"
  }

  # RKE2 supervisor/registration (agents -> servers) — VNet only
  security_rule {
    name                       = "rke2-supervisor-vnet"
    priority                   = 130
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*" 
    destination_port_range     = "9345"
    source_address_prefix      = "VirtualNetwork"
    destination_address_prefix = "*"
  }

  # Flannel VXLAN (if using default) — VNet only
  security_rule {
    name                       = "flannel-vxlan-vnet"
    priority                   = 140
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Udp"
    source_port_range          = "*" 
    destination_port_range     = "8472"
    source_address_prefix      = "VirtualNetwork"
    destination_address_prefix = "*"
  }

  # Kubelet/metrics (cluster-internal)
  security_rule {
    name                       = "kubelet-vnet"
    priority                   = 150
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*" 
    destination_port_range     = "10250"
    source_address_prefix      = "VirtualNetwork"
    destination_address_prefix = "*"
  }

  # etcd between servers (only used for multi-master/HA)
  security_rule {
    name                       = "etcd-vnet"
    priority                   = 160
    direction                  = "Inbound"
    access                     = "Allow"
    protocol                   = "Tcp"
    source_port_range          = "*" 
    destination_port_ranges    = ["2379", "2380"]
    source_address_prefix      = "VirtualNetwork"
    destination_address_prefix = "*"
  }
}

# ----- Common image reference (Ubuntu 22.04 LTS) -----
locals {
  ubuntu_publisher = "Canonical"
  ubuntu_offer     = "0001-com-ubuntu-server-jammy"
  ubuntu_sku       = "22_04-lts"
}

# ----- Masters -----
resource "azurerm_public_ip" "master" {
  count               = var.master_count
  name                = "${var.prefix}-m${count.index + 1}-pip"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_network_interface" "master" {
  count               = var.master_count
  name                = "${var.prefix}-m${count.index + 1}-nic"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name

  ip_configuration {
    name                          = "ipcfg"
    subnet_id                     = azurerm_subnet.subnet.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.master[count.index].id
  }

  tags = var.tags
}

resource "azurerm_network_interface_security_group_association" "master" {
  count                     = var.master_count
  network_interface_id      = azurerm_network_interface.master[count.index].id
  network_security_group_id = azurerm_network_security_group.nsg.id
}

resource "azurerm_linux_virtual_machine" "master" {
  count                           = var.master_count
  name                            = "${var.prefix}-m${count.index + 1}"
  resource_group_name             = azurerm_resource_group.rg.name
  location                        = azurerm_resource_group.rg.location
  size                            = var.master_vm_size
  admin_username                  = var.admin_username
  network_interface_ids           = [azurerm_network_interface.master[count.index].id]
  disable_password_authentication = true

  admin_ssh_key {
    username   = var.admin_username
    public_key = file(var.ssh_public_key)
  }

  os_disk {
    name                 = "${var.prefix}-m${count.index + 1}-osdisk"
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
    disk_size_gb         = var.os_disk_gb
  }

  source_image_reference {
    publisher = local.ubuntu_publisher
    offer     = local.ubuntu_offer
    sku       = local.ubuntu_sku
    version   = "latest"
  }

  # Ensure python3 present for Ansible
  custom_data = base64encode(file("cloud-init.yaml"))

  tags = var.tags
}

# ----- Workers -----
resource "azurerm_public_ip" "worker" {
  count               = var.worker_count
  name                = "${var.prefix}-w${count.index + 1}-pip"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name
  allocation_method   = "Static"
  sku                 = "Standard"
  tags                = var.tags
}

resource "azurerm_network_interface" "worker" {
  count               = var.worker_count
  name                = "${var.prefix}-w${count.index + 1}-nic"
  location            = azurerm_resource_group.rg.location
  resource_group_name = azurerm_resource_group.rg.name

  ip_configuration {
    name                          = "ipcfg"
    subnet_id                     = azurerm_subnet.subnet.id
    private_ip_address_allocation = "Dynamic"
    public_ip_address_id          = azurerm_public_ip.worker[count.index].id
  }

  tags = var.tags
}

resource "azurerm_network_interface_security_group_association" "worker" {
  count                     = var.worker_count
  network_interface_id      = azurerm_network_interface.worker[count.index].id
  network_security_group_id = azurerm_network_security_group.nsg.id
}

resource "azurerm_linux_virtual_machine" "worker" {
  count                           = var.worker_count
  name                            = "${var.prefix}-w${count.index + 1}"
  resource_group_name             = azurerm_resource_group.rg.name
  location                        = azurerm_resource_group.rg.location
  size                            = var.worker_vm_size
  admin_username                  = var.admin_username
  network_interface_ids           = [azurerm_network_interface.worker[count.index].id]
  disable_password_authentication = true

  admin_ssh_key {
    username   = var.admin_username
    public_key = file(var.ssh_public_key)
  }

  os_disk {
    name                 = "${var.prefix}-w${count.index + 1}-osdisk"
    caching              = "ReadWrite"
    storage_account_type = "Standard_LRS"
    disk_size_gb         = var.os_disk_gb
  }

  source_image_reference {
    publisher = local.ubuntu_publisher
    offer     = local.ubuntu_offer
    sku       = local.ubuntu_sku
    version   = "latest"
  }

  custom_data = base64encode(file("cloud-init.yaml"))

  tags = var.tags
}
