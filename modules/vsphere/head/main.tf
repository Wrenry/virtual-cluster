locals {
  prefix_len = split("/", var.cluster_cidr)[1]

  metadata = {
    "instance-id"    = var.name
    "local-hostname" = var.name
    network = {
      version = 2
      ethernets = {
        mgmt = {
          match       = { macaddress = var.mac_mgmt }
          addresses   = ["${var.mgmt_ip}/24"]
          routes      = [{ to = "0.0.0.0/0", via = var.mgmt_gateway }]
          nameservers = { addresses = var.dns_servers, search = var.dns_domain == null ? [] : [var.dns_domain] }
        }
        cluster = {
          match     = { macaddress = var.mac_cluster }
          addresses = ["${var.cluster_ip}/${local.prefix_len}"]
        }
      }
    }
  }

  userdata = join("\n", ["#cloud-config", yamlencode({
    users = [{
      name                = var.site.admin_user
      groups              = ["wheel"]
      shell               = "/bin/bash"
      ssh_authorized_keys = compact([var.site.ssh_pubkey])
    }]
    package_upgrade = false
  })])
}

resource "vsphere_virtual_machine" "head" {
  name             = var.name
  folder           = var.folder
  resource_pool_id = var.site.resource_pool_id
  datastore_id     = var.site.datastore_id

  num_cpus             = var.vcpu
  num_cores_per_socket = var.vcpu
  memory               = var.mem_mb
  guest_id             = var.template.guest_id
  firmware             = var.template.firmware
  scsi_type            = var.template.scsi_type

  network_interface {
    network_id     = var.site.mgmt_network_id
    adapter_type   = "vmxnet3"
    use_static_mac = true
    mac_address    = var.mac_mgmt
  }

  network_interface {
    network_id     = var.cluster_network_id
    adapter_type   = "vmxnet3"
    use_static_mac = true
    mac_address    = var.mac_cluster
  }

  disk {
    label            = "disk0"
    size             = var.template.disk_size
    thin_provisioned = true
  }

  # Data disk for /srv/nfs (home, apps, offline repo, scratch). Shows up as /dev/sdb.
  disk {
    label            = "disk1"
    unit_number      = 1
    size             = var.data_gb
    thin_provisioned = true
  }

  # Empty CD drive for the HEADKIT ISO. push-kit swaps the backing through the
  # REST API, so OpenTofu ignores later changes to it.
  cdrom {
    client_device = true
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

  lifecycle {
    ignore_changes = [cdrom, extra_config]
  }
}

output "name" {
  value = vsphere_virtual_machine.head.name
}
