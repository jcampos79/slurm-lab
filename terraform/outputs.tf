output "slurmctld_ip" {
  value = var.master.ip
}

output "login_ip" {
  value = var.login.ip
}

output "worker_ips" {
  value = { for k, v in local.workers : k => v.ip }
}

output "ansible_inventory_path" {
  value = local_file.ansible_inventory.filename
}
