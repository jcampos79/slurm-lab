# --- Environment plumbing (sensible defaults, rarely need to change) ---

variable "libvirt_uri" {
  description = "libvirt connection URI (qemu+ssh over WireGuard to the KVM host)"
  type        = string
  default     = "qemu+ssh://user@oem.saga.org/system?keyfile=/home/user/.ssh/id_rsa&known_hosts_verify=ignore"
}

variable "pool_name" {
  description = "Existing libvirt storage pool on the remote KVM host"
  type        = string
  default     = "default"
}

variable "storage_pool_path" {
  description = "Path to the storage pool ON THE REMOTE HOST (must already exist there)"
  type        = string
  default     = "/var/lib/libvirt/images"
}

variable "network_name" {
  description = "Name of the libvirt network to create for the slurm lab"
  type        = string
  default     = "slurm-lab-net"
}

variable "domain_suffix" {
  description = "DNS suffix appended to short hostnames in /etc/hosts"
  type        = string
  default     = "slurm.lab"
}

variable "ssh_public_key_path" {
  type    = string
  default = "~/.ssh/id_rsa.pub"
}

variable "ssh_user" {
  type    = string
  default = "ubuntu"
}

# --- Things you'll actually want to tune per environment ---
# No defaults on purpose: set these in terraform.tfvars
# (see terraform.tfvars.example).

variable "base_image_url" {
  description = "Cloud image fetched by the KVM host itself (Ubuntu 24.04 by default, but swappable)"
  type        = string
}

variable "network_cidr" {
  description = "CIDR for the isolated NAT network used by the cluster"
  type        = string
}

variable "network_gateway" {
  description = "Gateway address for the lab network (must be inside network_cidr)"
  type        = string
}

variable "master" {
  description = "slurmctld + slurmdbd + NFS server node sizing/IP"
  type = object({
    vcpu   = number
    memory = number # MiB
    disk   = number # GiB
    ip     = string
  })
}

variable "login" {
  description = "Login/submit node sizing/IP"
  type = object({
    vcpu   = number
    memory = number
    disk   = number
    ip     = string
  })
}

variable "worker_count" {
  description = "Number of compute (slurmd) nodes to provision"
  type        = number
}

variable "worker" {
  description = "Sizing applied to every worker node"
  type = object({
    vcpu   = number
    memory = number
    disk   = number
  })
}

variable "worker_ip_base" {
  description = "Workers get worker_ip_base + index, e.g. .21, .22, .23, .24"
  type        = string
}
