# Single-node Talos Kubernetes cluster (VM 107), replacing the k3s VM (100).
#
# One `terraform apply` creates the VM, installs and bootstraps Talos, and
# brings up Flux, which then installs everything else from
# gitlab.com/oleorhagen/orhagen-web-flux-cd (clusters/talos).
#
# The laptop can't reach 10.10.10.0/24, so Terraform talks to the Talos API
# through an SSH tunnel via pm1. Keep it open while running terraform:
#
#   ssh -N -L 50000:10.10.10.7:50000 -L 6443:10.10.10.7:6443 root@100.115.148.42
#
# Then:
#   terraform output -raw talosconfig > ~/.talos/config
#   terraform output -raw kubeconfig  > ~/.kube/talos.yaml
#
# Upgrades: bump talos_version (OS) and run `talosctl upgrade`, or
# `talosctl upgrade-k8s --to <version>` for Kubernetes. Flux follows 2.x on
# its own (see the FluxInstance in the flux repo).

locals {
  talos_version    = "v1.14.7"
  talos_node       = "10.10.10.7"
  talos_endpoint   = "127.0.0.1" # via the SSH tunnel above
  cluster_name     = "orhagen-web"
  cluster_endpoint = "https://${local.talos_node}:6443"

  flux_operator_version = "v0.64.0"
  flux_repo_url         = "ssh://git@gitlab.com/oleorhagen/orhagen-web-flux-cd"
  flux_repo_path        = "clusters/talos"
}

# --- Talos image ------------------------------------------------------------

data "talos_image_factory_extensions_versions" "this" {
  talos_version = local.talos_version
  filters = {
    names = ["qemu-guest-agent"]
  }
}

resource "talos_image_factory_schematic" "this" {
  schematic = yamlencode({
    customization = {
      systemExtensions = {
        officialExtensions = data.talos_image_factory_extensions_versions.this.extensions_info[*].name
      }
    }
  })
}

# nocloud: Talos reads its network settings from the Proxmox cloud-init drive.
data "talos_image_factory_urls" "this" {
  talos_version = local.talos_version
  schematic_id  = talos_image_factory_schematic.this.id
  platform      = "nocloud"
  architecture  = "amd64"
}

resource "proxmox_virtual_environment_download_file" "talos_iso" {
  node_name    = "pm1"
  datastore_id = "local"
  content_type = "iso"
  url          = data.talos_image_factory_urls.this.urls.iso
  file_name    = "talos-${local.talos_version}-${substr(talos_image_factory_schematic.this.id, 0, 8)}-nocloud-amd64.iso"
}

# --- VM -----------------------------------------------------------------------

resource "proxmox_virtual_environment_vm" "talos" {
  node_name     = "pm1"
  vm_id         = 107
  name          = "talos-1"
  description   = "Talos Kubernetes node for orhagen.no (managed by Terraform)"
  tags          = ["k8s", "orhagen.no", "talos"]
  bios          = "seabios"
  scsi_hardware = "virtio-scsi-single"
  started       = true
  # Off while pm1's freezes are investigated: started by hand, never
  # together with VM 100.
  on_boot = false

  cpu {
    cores = 2
    type  = "x86-64-v2-AES"
  }

  # Same as the k3s VM. At 4096 the full workload (monitoring stack, Loki,
  # MinIO, ...) ran the guest out of memory, and pm1 froze shortly after.
  # Don't run this together with VM 100: 2 x 8 GB doesn't fit on pm1.
  memory {
    dedicated = 8192
  }

  # System disk (/dev/sda): Talos itself, container images, etcd.
  disk {
    datastore_id = "local-lvm"
    interface    = "scsi0"
    file_format  = "raw"
    size         = 32
    iothread     = true
    discard      = "on"
    ssd          = true
  }

  # Data disk: the Talos user volume "data" at /var/mnt/data, where
  # local-path-provisioner puts PVCs and kavita keeps its books.
  disk {
    datastore_id = "t7-ssd"
    interface    = "scsi1"
    file_format  = "raw"
    size         = 100
    iothread     = true
    discard      = "on"
    ssd          = true
    backup       = true
  }

  # Boots the installer while the system disk is still empty.
  cdrom {
    file_id   = proxmox_virtual_environment_download_file.talos_iso.id
    interface = "ide2"
  }

  boot_order = ["scsi0", "ide2"]

  initialization {
    datastore_id = "local"
    interface    = "ide0"

    ip_config {
      ipv4 {
        address = "${local.talos_node}/24"
        gateway = "10.10.10.1"
      }
    }

    dns {
      servers = ["192.168.1.1"]
    }
  }

  network_device {
    bridge   = "vmbr0"
    model    = "virtio"
    firewall = true
  }

  operating_system {
    type = "l26"
  }

  agent {
    enabled = true
    type    = "virtio"
  }
}

# --- Talos configuration --------------------------------------------------------

resource "talos_machine_secrets" "this" {
  talos_version = local.talos_version
}

data "talos_machine_configuration" "this" {
  cluster_name     = local.cluster_name
  cluster_endpoint = local.cluster_endpoint
  machine_type     = "controlplane"
  machine_secrets  = talos_machine_secrets.this.machine_secrets
  talos_version    = local.talos_version

  # Talos >= 1.14 generates the multi-document config format, and refuses
  # settings duplicated in the legacy v1alpha1 document. So install, hostname,
  # apiserver SANs and control-plane scheduling are patched into their own
  # documents below rather than under machine/cluster.
  config_patches = [
    yamlencode({
      machine = {
        # Reached through the SSH tunnel as 127.0.0.1.
        certSANs = [local.talos_endpoint, local.talos_node]
      }
      cluster = {
        # Applied once at bootstrap; afterwards Flux manages the operator and
        # the FluxInstance from the flux repo.
        extraManifests = [
          "https://github.com/controlplaneio-fluxcd/flux-operator/releases/download/${local.flux_operator_version}/install.yaml",
        ]
        inlineManifests = [
          {
            name     = "flux-bootstrap"
            contents = local.flux_bootstrap_manifests
          },
        ]
      }
    }),
    yamlencode({
      apiVersion = "v1alpha1"
      kind       = "UnattendedInstallConfig"
      installer = {
        image = data.talos_image_factory_urls.this.urls.installer
      }
      provisioning = {
        diskSelector = {
          match = "disk.dev_path == \"/dev/sda\""
        }
      }
    }),
    yamlencode({
      apiVersion = "v1alpha1"
      kind       = "HostnameConfig"
      auto       = { "$patch" = "delete" } # conflicts with a static hostname
      hostname   = "talos-1"
    }),
    yamlencode({
      apiVersion    = "v1alpha1"
      kind          = "KubeAPIServerConfig"
      certExtraSANs = [local.talos_endpoint, local.talos_node]
    }),
    # Single node: allow workloads on the control plane.
    yamlencode({
      apiVersion = "v1alpha1"
      kind       = "KubeNodeConfig"
      taints     = { "$patch" = "delete" }
    }),
    yamlencode({
      apiVersion = "v1alpha1"
      kind       = "UserVolumeConfig"
      name       = "data"
      provisioning = {
        diskSelector = {
          match = "!system_disk && disk.size > 50u * GB"
        }
        minSize = "50GiB"
        grow    = true
      }
      filesystem = {
        type = "xfs"
      }
    }),
  ]
}

locals {
  flux_bootstrap_manifests = join("\n---\n", [
    yamlencode({
      apiVersion = "v1"
      kind       = "Namespace"
      metadata   = { name = "flux-system" }
    }),
    # Deploy key for the flux repo (write access, for image automation).
    yamlencode({
      apiVersion = "v1"
      kind       = "Secret"
      metadata   = { name = "flux-system", namespace = "flux-system" }
      type       = "Opaque"
      stringData = {
        identity       = var.flux_git_identity
        "identity.pub" = var.flux_git_identity_pub
        known_hosts    = var.flux_git_known_hosts
      }
    }),
    # Decrypts the SOPS secrets in the flux repo.
    yamlencode({
      apiVersion = "v1"
      kind       = "Secret"
      metadata   = { name = "sops-age", namespace = "flux-system" }
      type       = "Opaque"
      stringData = {
        "age.agekey" = var.sops_age_key
      }
    }),
    # Keep in step with clusters/talos/flux-system/flux-instance.yaml in the
    # flux repo, which takes over after bootstrap.
    yamlencode({
      apiVersion = "fluxcd.controlplane.io/v1"
      kind       = "FluxInstance"
      metadata   = { name = "flux", namespace = "flux-system" }
      spec = {
        distribution = {
          version  = "2.x"
          registry = "ghcr.io/fluxcd"
        }
        components = [
          "source-controller",
          "kustomize-controller",
          "helm-controller",
          "notification-controller",
          "image-reflector-controller",
          "image-automation-controller",
        ]
        cluster = {
          type          = "kubernetes"
          networkPolicy = true
        }
        sync = {
          kind       = "GitRepository"
          url        = local.flux_repo_url
          ref        = "refs/heads/master"
          path       = local.flux_repo_path
          pullSecret = "flux-system"
        }
      }
    }),
  ])
}

resource "talos_machine_configuration_apply" "this" {
  client_configuration        = talos_machine_secrets.this.client_configuration
  machine_configuration_input = data.talos_machine_configuration.this.machine_configuration
  node                        = local.talos_node
  endpoint                    = local.talos_endpoint

  depends_on = [proxmox_virtual_environment_vm.talos]
}

resource "talos_machine_bootstrap" "this" {
  client_configuration = talos_machine_secrets.this.client_configuration
  node                 = local.talos_node
  endpoint             = local.talos_endpoint

  depends_on = [talos_machine_configuration_apply.this]
}

resource "talos_cluster_kubeconfig" "this" {
  client_configuration = talos_machine_secrets.this.client_configuration
  node                 = local.talos_node
  endpoint             = local.talos_endpoint

  depends_on = [talos_machine_bootstrap.this]
}

data "talos_client_configuration" "this" {
  cluster_name         = local.cluster_name
  client_configuration = talos_machine_secrets.this.client_configuration
  endpoints            = [local.talos_endpoint]
  nodes                = [local.talos_node]
}

output "talosconfig" {
  value     = data.talos_client_configuration.this.talos_config
  sensitive = true
}

output "kubeconfig" {
  description = "Points at 127.0.0.1:6443, i.e. the SSH tunnel"
  value       = replace(talos_cluster_kubeconfig.this.kubeconfig_raw, local.cluster_endpoint, "https://${local.talos_endpoint}:6443")
  sensitive   = true
}
