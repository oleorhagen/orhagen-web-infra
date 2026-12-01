import {
  to = proxmox_virtual_environment_vm.k3s_server
  id = "pm1/100"
}

resource "proxmox_virtual_environment_vm" "k3s_server" {
  node_name     = "pm1"
  vm_id         = 100
  name          = "orhagen-no-server"
  description   = "k3s server for orhagen.no"
  tags          = ["k8s", "orhagen.no"]
  bios          = "seabios"
  scsi_hardware = "virtio-scsi-single"
  started       = true

  cpu {
    cores   = 2
    sockets = 1
    type    = "x86-64-v2-AES"
    units   = 1024
  }

  memory {
    dedicated = 8192
  }

  # Root disk (Ubuntu, k3s binaries, container images).
  disk {
    datastore_id      = "local-lvm"
    interface         = "scsi0"
    file_format       = "raw"
    path_in_datastore = "vm-100-disk-0"
    size              = 35
    iothread          = true
    discard           = "on" # pass guest fstrim through to the thin pool
    ssd               = true
    backup            = true
  }

  # Data disk: /data in the guest (ext4, label "data"), where k3s local-path
  # puts PVCs. Formatting/mounting is CFEngine's job (role_k3s_server).
  # Grow with `size` here, then `resize2fs /dev/sdb` in the guest.
  disk {
    datastore_id      = "t7-ssd"
    interface         = "scsi1"
    file_format       = "raw"
    path_in_datastore = "vm-100-disk-0"
    size              = 100
    iothread          = true
    discard           = "on"
    ssd               = true
    backup            = true
  }

  initialization {
    datastore_id = "local"
    interface    = "ide0"
  }

  network_device {
    bridge      = "vmbr0"
    model       = "virtio"
    mac_address = "BC:24:11:82:2A:BE"
    firewall    = true
  }

  operating_system {
    type = "l26"
  }

  agent {
    enabled = true
    timeout = "15m"
    trim    = false
    type    = "virtio"
  }
}
