import {
  to = proxmox_virtual_environment_container.postgresql_server
  id = "pm1/102"
}

resource "proxmox_virtual_environment_container" "postgresql_server" {
  description  = "PostgreSQL database server (TurnKey)"
  node_name    = "pm1"
  vm_id        = 102
  started      = true
  unprivileged = true

  console {
    enabled   = true
    tty_count = 2
    type      = "tty"
  }

  cpu {
    architecture = "amd64"
  }

  disk {
    datastore_id = "local-lvm"
    size         = 8
  }

  memory {
    dedicated = 1024
    swap      = 0
  }

  initialization {
    hostname = "postgresql-server-turnkey"

    ip_config {
      ipv4 {
        address = "10.10.10.100/24"
        gateway = "10.10.10.1"
      }
    }
  }

  network_interface {
    bridge      = "vmbr0"
    name        = "eth0"
    mac_address = "BC:24:11:CF:B7:7C"
    firewall    = true
  }

  operating_system {
    template_file_id = ""
    type             = "debian"
  }
}


import {
  to = proxmox_virtual_environment_container.fileserver
  id = "pm1/103"
}

resource "proxmox_virtual_environment_container" "fileserver" {
  description  = "Fileserver NFS/SMB (TurnKey)"
  node_name    = "pm1"
  vm_id        = 103
  started      = true
  unprivileged = false

  console {
    enabled   = true
    tty_count = 2
    type      = "tty"
  }

  cpu {
    architecture = "amd64"
  }

  disk {
    datastore_id = "local-lvm"
    size         = 8
  }

  memory {
    dedicated = 512
    swap      = 512
  }

  initialization {
    hostname = "fileserver-turnkey"

    ip_config {
      ipv4 {
        address = "10.10.10.101/24"
        gateway = "10.10.10.1"
      }
    }
  }

  mount_point {
    path      = "/mnt/wddisk"
    volume    = "t7-ssd:vm-103-disk-0"
    size      = "100G"
    backup    = true
    replicate = true
  }

  mount_point {
    path      = "/var/wddisk"
    volume    = "t7-ssd:vm-103-disk-1"
    size      = "100G"
    backup    = true
    replicate = true
  }

  network_interface {
    bridge      = "vmbr0"
    name        = "eth0"
    mac_address = "BC:24:11:C9:C4:A4"
    firewall    = true
  }

  operating_system {
    template_file_id = ""
    type             = "debian"
  }
}


resource "proxmox_virtual_environment_download_file" "debian12_template" {
  content_type = "vztmpl"
  datastore_id = "local"
  node_name    = "pm1"
  url          = "http://download.proxmox.com/images/system/debian-12-standard_12.12-1_amd64.tar.zst"
}

resource "proxmox_virtual_environment_container" "cfengine_hub" {
  description   = "CFEngine policy hub"
  node_name     = "pm1"
  vm_id         = 105
  started       = true
  unprivileged  = true
  start_on_boot = true

  console {
    enabled   = true
    tty_count = 2
    type      = "tty"
  }

  cpu {
    architecture = "amd64"
    cores        = 1
  }

  disk {
    datastore_id = "local-lvm"
    size         = 8
  }

  memory {
    dedicated = 512
    swap      = 0
  }

  initialization {
    hostname = "cfengine-hub"

    ip_config {
      ipv4 {
        address = "10.10.10.105/24"
        gateway = "10.10.10.1"
      }
    }

    user_account {
      keys = [var.ssh_public_key]
    }
  }

  network_interface {
    bridge   = "vmbr0"
    name     = "eth0"
    firewall = true
  }

  operating_system {
    template_file_id = proxmox_virtual_environment_download_file.debian12_template.id
    type             = "debian"
  }

  device_passthrough {
    path = "/dev/net/tun"
    mode = "0666"
  }

  lifecycle {
    # The template is only used at creation; it may be removed from storage later.
    ignore_changes = [operating_system[0].template_file_id]
  }
}

resource "proxmox_virtual_environment_download_file" "debian13_template" {
  content_type = "vztmpl"
  datastore_id = "local"
  node_name    = "pm1"
  url          = "http://download.proxmox.com/images/system/debian-13-standard_13.6-1_amd64.tar.zst"
}

# Replaces the TurnKey fileserver (103). Unprivileged: Samba only. k3s keeps
# its own data on the VM's local /data disk, so no NFS is needed here.
resource "proxmox_virtual_environment_container" "fileserver_v2" {
  description   = "Fileserver (Samba), configured by CFEngine role_fileserver"
  node_name     = "pm1"
  vm_id         = 106
  started       = true
  unprivileged  = true
  start_on_boot = true

  features {
    nesting = true
  }

  console {
    enabled   = true
    tty_count = 2
    type      = "tty"
  }

  cpu {
    architecture = "amd64"
    cores        = 1
  }

  disk {
    datastore_id = "local-lvm"
    size         = 8
  }

  # Shared data lives on the T7 SSD, not on the root disk.
  mount_point {
    volume = "t7-ssd"
    size   = "100G"
    path   = "/srv/share"
    backup = true
  }

  memory {
    dedicated = 512
    swap      = 512
  }

  initialization {
    hostname = "fileserver"

    ip_config {
      ipv4 {
        address = "10.10.10.106/24"
        gateway = "10.10.10.1"
      }
    }

    user_account {
      keys = [var.ssh_public_key]
    }
  }

  network_interface {
    bridge   = "vmbr0"
    name     = "eth0"
    firewall = true
  }

  operating_system {
    template_file_id = proxmox_virtual_environment_download_file.debian13_template.id
    type             = "debian"
  }

  # No /dev/net/tun passthrough: the API token isn't root@pam, which Proxmox
  # requires for it. install-tailscale falls back to userspace networking.

  lifecycle {
    # The template is only used at creation; it may be removed from storage later.
    ignore_changes = [operating_system[0].template_file_id]
  }
}
