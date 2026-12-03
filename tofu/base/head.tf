locals {
  head_metadata = {
    "instance-id"    = "hpc-head"
    "local-hostname" = "hpc-head"
    network = {
      version = 2
      ethernets = {
        mgmt = {
          match       = { macaddress = var.head_mac_mgmt }
          addresses   = ["${var.head_ip_mgmt}/24"]
          routes      = [{ to = "default", via = var.mgmt_gateway }]
          nameservers = { addresses = var.dns_servers, search = var.dns_domain == null ? [] : [var.dns_domain] }
        }
        cluster = {
          match     = { macaddress = var.head_mac_cluster }
          addresses = ["${local.cfg.network.head_ip}/24"]
        }
      }
    }
  }

  head_userdata = join("\n", ["#cloud-config", yamlencode({
    users = [{
      name                = var.admin_user
      groups              = ["wheel"]
      shell               = "/bin/bash"
      ssh_authorized_keys = [var.operator_ssh_pubkey]
    }]
    package_upgrade = false
  })])
}

resource "vsphere_virtual_machine" "head" {
  name             = "hpc-head"
  folder           = var.folder
  resource_pool_id = data.vsphere_resource_pool.pool.id
  datastore_id     = data.vsphere_datastore.ds.id

  num_cpus             = var.head_vcpu
  num_cores_per_socket = var.head_vcpu
  memory               = var.head_mem_mb
  guest_id             = data.vsphere_virtual_machine.template.guest_id
  firmware             = data.vsphere_virtual_machine.template.firmware
  scsi_type            = data.vsphere_virtual_machine.template.scsi_type

  network_interface {
    network_id     = data.vsphere_network.mgmt.id
    adapter_type   = "vmxnet3"
    use_static_mac = true
    mac_address    = var.head_mac_mgmt
  }

  network_interface {
    network_id     = data.vsphere_network.cluster.id
    adapter_type   = "vmxnet3"
    use_static_mac = true
    mac_address    = var.head_mac_cluster
  }

  disk {
    label            = "disk0"
    size             = data.vsphere_virtual_machine.template.disks[0].size
    thin_provisioned = true
  }

  # Data disk for /srv/nfs (home, apps, offline repo, scratch). Shows up as /dev/sdb.
  disk {
    label            = "disk1"
    unit_number      = 1
    size             = var.head_data_gb
    thin_provisioned = true
  }

  # Empty CD drive for the HEADKIT ISO. push-kit swaps the backing through the
  # REST API, so OpenTofu ignores later changes to it.
  cdrom {
    client_device = true
  }

  clone {
    template_uuid = data.vsphere_virtual_machine.template.id
  }

  extra_config = {
    "guestinfo.metadata"          = base64encode(yamlencode(local.head_metadata))
    "guestinfo.metadata.encoding" = "base64"
    "guestinfo.userdata"          = base64encode(local.head_userdata)
    "guestinfo.userdata.encoding" = "base64"
  }

  lifecycle {
    ignore_changes = [cdrom, extra_config]
  }
}

output "head_name" {
  value = vsphere_virtual_machine.head.name
}

output "head_moid" {
  value = vsphere_virtual_machine.head.moid
}
