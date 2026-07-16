locals {
  ssh_public_key = trimspace(file(var.ssh_public_key_path))

  workers = {
    for i in range(var.worker_count) :
    "worker${i + 1}" => {
      ip = "${var.worker_ip_base}${i + 1}" # .21, .22, .23, .24
    }
  }

  all_nodes = merge(
    {
      "slurmctld" = { ip = var.master.ip, role = "master" }
      "login"     = { ip = var.login.ip, role = "login" }
    },
    { for k, v in local.workers : k => { ip = v.ip, role = "worker" } }
  )

  vcpu_for = {
    for k, v in local.all_nodes :
    k => (k == "slurmctld" ? var.master.vcpu : k == "login" ? var.login.vcpu : var.worker.vcpu)
  }
  memory_for = {
    for k, v in local.all_nodes :
    k => (k == "slurmctld" ? var.master.memory : k == "login" ? var.login.memory : var.worker.memory)
  }
  disk_gb_for = {
    for k, v in local.all_nodes :
    k => (k == "slurmctld" ? var.master.disk : k == "login" ? var.login.disk : var.worker.disk)
  }
}

resource "libvirt_pool" "slurm-lab" {
  name = "slurm-lab-pool"
  type = "dir"

  target = {
    path = var.storage_pool_path
  }
  
  create = {
    build = true
    start = true
    autostart = true
  }
}


# --- Base image: fetched once by the KVM host itself (create.content.url
# streams it into the pool via the libvirt API), all VM disks are qcow2
# backed by this. ---
resource "libvirt_volume" "base" {
  name = "slurm-lab-ubuntu-2404-base.qcow2"
  pool = libvirt_pool.slurm-lab.name

  target = {
    format = {
      type = "qcow2"
    }
  }

  create = {
    content = {
      url = var.base_image_url
    }
  }
}

# --- Per-node writable disk (backed by the base image) ---
resource "libvirt_volume" "disk" {
  for_each = local.all_nodes

  name     = "slurm-lab-${each.key}.qcow2"
  pool     = libvirt_pool.slurm-lab.name
  capacity = local.disk_gb_for[each.key] * 1024 * 1024 * 1024 # GiB -> bytes

  target = {
    format = {
      type = "qcow2"
    }
  }

  backing_store = {
    path = libvirt_volume.base.path
    format = {
      type = "qcow2"
    }
  }
}

# --- cloud-init: the disk resource only renders a local ISO (no pool
# upload); we wrap its output in a libvirt_volume to actually push it to
# the remote pool, per the provider's own migration guide. ---
resource "libvirt_cloudinit_disk" "init" {
  for_each = local.all_nodes

  name = "slurm-lab-${each.key}-cloudinit"

  user_data = templatefile("${path.module}/cloud-init/user-data.tpl", {
    hostname       = each.key
    domain_suffix  = var.domain_suffix
    ssh_user       = var.ssh_user
    ssh_public_key = local.ssh_public_key
  })

  network_config = templatefile("${path.module}/cloud-init/network-config.tpl", {
    ip_address    = each.value.ip
    gateway       = var.network_gateway
    domain_suffix = var.domain_suffix
  })

  meta_data = yamlencode({
    "instance-id"    = each.key
    "local-hostname" = each.key
  })
}

resource "libvirt_volume" "cloudinit" {
  for_each = local.all_nodes

  name = "slurm-lab-${each.key}-cloudinit.iso"
  pool = libvirt_pool.slurm-lab.name

  #  target = {
  #  format = {
  #    type = "iso"
  #  }
  #}

  create = {
    content = {
      url = libvirt_cloudinit_disk.init[each.key].path
    }
  }
}

# --- Domains ---
resource "libvirt_domain" "node" {
  for_each = local.all_nodes

  name        = "slurm-lab-${each.key}"
  type        = "kvm"
  memory      = local.memory_for[each.key]
  memory_unit = "MiB"
  vcpu        = local.vcpu_for[each.key]
  autostart   = true
  running     = true

  os = {
    type         = "hvm"
    type_arch    = "x86_64"
    type_machine = "q35"
    boot_devices = [{
      dev = "hd"
    }]
  }

  features = {
    acpi = true
  }
  
  cpu = {
    mode = "host-passthrough"
  }

  devices = {
    disks = [
      {
        # cloud-init seed ISO. q35 has no legacy IDE controller, so this
        # has to ride on SATA (AHCI) rather than IDE.
        device = "cdrom"
        source = {
          volume = {
          pool   = libvirt_volume.cloudinit[each.key].pool
          volume = libvirt_volume.cloudinit[each.key].name
        }
      }
        target = {
          dev = "sda"
          bus = "sata"
        }
      },
      {
        #      device = "disk"
        source = {
          volume = {
          pool   = libvirt_volume.disk[each.key].pool
          volume = libvirt_volume.disk[each.key].name
        }
      }
      driver = {
        type = "qcow2"
      }
        target = {
          dev = "vda"
          bus = "virtio"
        }
      }
    ]

    interfaces = [
      {
        type = "network"
        model = {
          type = "virtio"
        }
        source = {
          network = { network = libvirt_network.slurm_lab.name }
        }
      }
    ]
    consoles = [{
      type   = "pty"
      target_port = "0"
      target_type = "serial"
    }]

    graphics = [{
      vnc = {
        autoport = "yes"
        listen = "0.0.0.0"
      }
    }]
  }

  # We assign IPs ourselves via cloud-init network-config (see
  # variables.tf), so we don't need wait_for_ip / the
  # libvirt_domain_interface_addresses data source here — the
  # remote-exec provisioner below just needs the guest's SSH to come up
  # on the static address we already know.
  #  provisioner "remote-exec" {
  #    inline = ["cloud-init status --wait"]
  #
  #    connection {
  #      type        = "ssh"
  #      user        = var.ssh_user
  #      host        = each.value.ip
  #      private_key = file(replace(var.ssh_public_key_path, ".pub", ""))
  #      timeout     = "5m"
  #    }
  #  }
  }

# --- Generate the Ansible inventory dynamically, same pattern as k8s-devops ---
resource "local_file" "ansible_inventory" {
  filename = "${path.module}/../ansible/inventory/hosts.ini"
  content = templatefile("${path.module}/templates/hosts.ini.tpl", {
    master_ip     = var.master.ip
    login_ip      = var.login.ip
    workers       = local.workers
    ssh_user      = var.ssh_user
    ssh_key_path = var.ssh_public_key_path
    domain_suffix = var.domain_suffix
  })
}
