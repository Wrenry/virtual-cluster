locals {
  metadata = {
    "instance-id"    = var.name
    "local-hostname" = "hpc-image"
    network = {
      version = 2
      ethernets = {
        cluster = {
          match       = { macaddress = var.mac_address }
          addresses   = [var.ip_cidr]
          nameservers = { addresses = [var.dns_server], search = [var.dns_domain] }
        }
      }
    }
  }

  userdata = join("\n", ["#cloud-config", yamlencode({
    users = [{
      name                = var.site.admin_user
      groups              = ["wheel"]
      shell               = "/bin/bash"
      ssh_authorized_keys = [var.site.ssh_pubkey, var.head_root_pubkey]
    }]
    disable_root        = false
    ssh_authorized_keys = compact([var.site.ssh_pubkey])
    package_upgrade     = false
  })])
}

resource "vsphere_virtual_machine" "image" {
  name             = var.name
  folder           = var.folder
  resource_pool_id = var.site.resource_pool_id
  datastore_id     = var.site.datastore_id

  num_cpus             = 2
  num_cores_per_socket = 2
  memory               = 4096
  guest_id             = var.template.guest_id
  firmware             = var.template.firmware
  scsi_type            = var.template.scsi_type

  network_interface {
    network_id     = var.network_id
    adapter_type   = "vmxnet3"
    use_static_mac = true
    mac_address    = var.mac_address
  }

  disk {
    label            = "disk0"
    size             = var.template.disk_size
    thin_provisioned = true
  }

  clone {
    template_uuid = var.template.id
  }

  extra_config = {
    "guestinfo.metadata"          = base64encode(yamlencode(local.metadata))
    "guestinfo.metadata.encoding" = "base64"
    "guestinfo.userdata"          = base64encode(local.userdata)
    "guestinfo.userdata.encoding" = "base64"
  }

  # No gateway on the cluster VLAN, so never wait for a routable address
  wait_for_guest_net_routable = false
  wait_for_guest_net_timeout  = 0
}

output "name" {
  value = vsphere_virtual_machine.image.name
}
