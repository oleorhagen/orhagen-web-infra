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

  disk {
    datastore_id      = "local"
    interface         = "scsi0"
    file_format       = "qcow2"
    path_in_datastore = "100/vm-100-disk-0.qcow2"
    size              = 25
    iothread          = true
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

  lifecycle {
    ignore_changes = [disk]
  }
}
