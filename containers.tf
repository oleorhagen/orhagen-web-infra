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
    datastore_id = "local"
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
    datastore_id = "local"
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
    volume    = "wddisk-lvm:vm-103-disk-2"
    size      = "100G"
    backup    = true
    replicate = true
  }

  mount_point {
    path      = "/var/wddisk"
    volume    = "wddisk-lvm:vm-103-disk-3"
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


import {
  to = proxmox_virtual_environment_container.pve_backup
  id = "pm1/104"
}

resource "proxmox_virtual_environment_container" "pve_backup" {
  description  = "Backup server - external hard drive"
  node_name    = "pm1"
  vm_id        = 104
  started      = true
  unprivileged = true

  console {
    enabled   = true
    tty_count = 2
    type      = "tty"
  }

  cpu {
    architecture = "amd64"
    cores        = 4
    units        = 1024
  }

  disk {
    datastore_id = "wddisk-lvm"
    size         = 100
  }

  memory {
    dedicated = 4096
    swap      = 4096
  }

  initialization {
    hostname = "pve-backup"

    ip_config {
      ipv4 {
        address = "10.10.10.104/24"
        gateway = "10.10.10.1"
      }
    }
  }

  network_interface {
    bridge      = "vmbr0"
    name        = "eth0"
    mac_address = "BC:24:11:D8:88:CE"
    firewall    = true
  }

  operating_system {
    template_file_id = ""
    type             = "debian"
  }
}
