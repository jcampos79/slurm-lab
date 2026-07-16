version: 2
ethernets:
  enp1s0:
    dhcp4: false
    addresses:
      - ${ip_address}/24
    gateway4: ${gateway}
    nameservers:
      addresses:
        - ${gateway}
      search:
        - ${domain_suffix}
