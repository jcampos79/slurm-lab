#cloud-config
hostname: ${hostname}
fqdn: ${hostname}.${domain_suffix}
manage_etc_hosts: false

users:
  - name: ${ssh_user}
    sudo: ALL=(ALL) NOPASSWD:ALL
    groups: sudo
    shell: /bin/bash
    ssh_authorized_keys:
      - ${ssh_public_key}

package_update: true
package_upgrade: true
packages:
  - qemu-guest-agent
  - python3
  - python3-apt

runcmd:
  - systemctl enable --now qemu-guest-agent
  - [ "sh", "-c", "echo 'net.ipv4.ip_forward=1' >> /etc/sysctl.conf" ]

power_state:
  mode: reboot
  message: "cloud-init finished, rebooting to apply hostname"
  condition: true
