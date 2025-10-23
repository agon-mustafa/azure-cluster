output "masters_public_ips" {
  value = azurerm_public_ip.master[*].ip_address
}

output "workers_public_ips" {
  value = azurerm_public_ip.worker[*].ip_address
}

output "masters_private_ips" {
  value = [for nic in azurerm_network_interface.master : nic.private_ip_address]
}

output "workers_private_ips" {
  value = [for nic in azurerm_network_interface.worker : nic.private_ip_address]
}
