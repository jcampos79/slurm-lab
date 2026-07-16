terraform {
  required_version = ">= 1.5.0"

  required_providers {
    # 0.9.x is a from-scratch rewrite of this provider (different plugin
    # framework, schema mirrors libvirt XML almost 1:1 instead of the old
    # abstracted/flattened attributes). See README.md "Provider version
    # notes" before touching main.tf/network.tf.
    libvirt = {
      source  = "dmacvicar/libvirt"
      version = "0.9.8"
    }
    local = {
      source  = "hashicorp/local"
      version = "~> 2.4"
    }
  }
}

provider "libvirt" {
  # KVM host reached over WireGuard, same as k8s-devops.
  uri = var.libvirt_uri
}
