variable "prefix" {
  type    = string
  default = "rke2"
}

variable "location" {
  type    = string
  default = "westeurope"
}

variable "vnet_cidr" {
  type    = string
  default = "10.20.0.0/16"
}

variable "subnet_cidr" {
  type    = string
  default = "10.20.1.0/24"
}

variable "my_ip_cidr" {
  type        = string
  description = "Your public IP with /32, e.g. 1.2.3.4/32"
}

variable "admin_username" {
  type    = string
  default = "ubuntu"
}

variable "ssh_public_key" {
  type        = string
  description = "Path to your public key, e.g. ~/.ssh/id_ed25519.pub"
}

variable "master_count" {
  type    = number
  default = 1
}

variable "worker_count" {
  type    = number
  default = 2
}

variable "master_vm_size" {
  type    = string
  default = "Standard_B2s"
}

variable "worker_vm_size" {
  type    = string
  default = "Standard_B2s"
}

variable "os_disk_gb" {
  type    = number
  default = 40
}

variable "tags" {
  type = map(string)
  default = {
    purpose = "rke2-lab"
    owner   = "you"
  }
}
