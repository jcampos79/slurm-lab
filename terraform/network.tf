# NOTE on provider 0.9.x: this resource's schema was rewritten to mirror
# libvirt's network XML closely instead of the old flattened/convenience
# attributes. Confirmed transform from the maintainer's own migration notes:
#   0.7.x: mode = "nat"        -> 0.9.x: forward = { mode = "nat" }
#   0.7.x: bridge = "virbr1"   -> 0.9.x: bridge  = { name = "virbr1" }
# The "addresses" convenience field (list of CIDRs) is gone in 0.9.x's
# "no abstraction" design; the subnet is now declared via `ips`, which
# mirrors libvirt's <ip address='' prefix=''> element directly.
#
# DHCP is intentionally left disabled: every node in this lab gets a
# static IP from cloud-init's network-config (see cloud-init/network-
# config.tpl), so we don't need libvirt's own DHCP server on this network.
#
# If `terraform apply` reports an error on this resource, check the
# resource schema shipped with the provider you actually installed:
#   terraform init
#   terraform providers schema -json | jq \
#     '.provider_schemas."registry.terraform.io/dmacvicar/libvirt".resource_schemas.libvirt_network'
resource "libvirt_network" "slurm_lab" {
  name = var.network_name

  forward = {
    mode = "nat"
  }

  domain = {
    name = var.domain_suffix
    localOnly = false
  }

  ips = [
    {
      address = var.network_gateway
      prefix  = tonumber(split("/", var.network_cidr)[1])
      dhcp = {
        enabled = false
      }
    }
  ]

  autostart = true
}
