locals {
  cls    = lookup(local.cfg.classes, var.class, null)
  prefix = "vc-${var.class}-${var.request_id}"
  names  = [for i in range(var.node_count) : format("%s-%03d", local.prefix, i + 1)]
}

resource "vsphere_virtual_machine" "worker" {
  count            = var.node_count
  name             = local.names[count.index]
  folder           = "${var.folder}/workers"
  resource_pool_id = data.vsphere_resource_pool.pool.id
  datastore_id     = data.vsphere_datastore.ds.id

  num_cpus             = try(local.cls.vcpu, 1)
  num_cores_per_socket = try(local.cls.vcpu / local.cls.sockets, 1)
  memory               = try(local.cls.mem_gb, 1) * 1024
  # Fully reserved: no swap file, no ballooning, and ESXi refuses to power on
  # a worker that doesn't fit the pool.
  memory_reservation_locked_to_max = true

  guest_id  = data.vsphere_virtual_machine.template.guest_id
  firmware  = data.vsphere_virtual_machine.template.firmware
  scsi_type = data.vsphere_virtual_machine.template.scsi_type

  network_interface {
    network_id   = data.vsphere_network.cluster.id
    adapter_type = "vmxnet3"
  }

  # Linked clones must keep the template's disk size
  disk {
    label            = "disk0"
    size             = data.vsphere_virtual_machine.template.disks[0].size
    thin_provisioned = data.vsphere_virtual_machine.template.disks[0].thin_provisioned
  }

  clone {
    template_uuid = data.vsphere_virtual_machine.template.id
    linked_clone  = true
  }

  # cloud-init (VMware guestinfo datasource) sets the hostname; DHCP from the
  # head node's dnsmasq (no network config here means DHCP on the first NIC),
  # and hpc-dhcp-refresh re-registers the real name in DNS.
  extra_config = {
    "guestinfo.metadata" = base64encode(yamlencode({
      "instance-id"    = local.names[count.index]
      "local-hostname" = local.names[count.index]
    }))
    "guestinfo.metadata.encoding" = "base64"
    "guestinfo.userdata" = base64encode(join("\n", ["#cloud-config", yamlencode({
      users = [{
        name                = var.admin_user
        groups              = ["wheel"]
        ssh_authorized_keys = [var.operator_ssh_pubkey]
      }]
      disable_root    = false
      package_upgrade = false
    })]))
    "guestinfo.userdata.encoding" = "base64"
  }

  # No gateway on the cluster VLAN. Slurm registration is the health check.
  wait_for_guest_net_routable = false
  wait_for_guest_net_timeout  = 0

  lifecycle {
    precondition {
      condition     = local.cls != null
      error_message = "class must be one of: ${join(", ", keys(local.cfg.classes))}."
    }
    precondition {
      condition     = can(regex("^[0-9]{4}$", var.request_id))
      error_message = "request_id must be four digits, e.g. 0001."
    }
    precondition {
      condition     = var.node_count >= 1 && var.node_count <= try(local.cls.max_nodes, 0)
      error_message = "node_count must be between 1 and the class's max_nodes."
    }
  }
}

output "workers" {
  value = vsphere_virtual_machine.worker[*].name
}
