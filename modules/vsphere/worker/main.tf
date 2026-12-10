locals {
  names = [for i in range(var.node_count) : format("%s-%03d", var.prefix, i + 1)]
}

resource "vsphere_virtual_machine" "worker" {
  count            = var.node_count
  name             = local.names[count.index]
  folder           = var.folder
  resource_pool_id = var.site.resource_pool_id
  datastore_id     = var.site.datastore_id

  num_cpus             = var.class.vcpu
  num_cores_per_socket = var.class.vcpu / var.class.sockets
  memory               = var.class.mem_gb * 1024
  # Fully reserved: no swap file, no ballooning, and ESXi refuses to power on
  # a worker that doesn't fit the pool.
  memory_reservation_locked_to_max = true

  guest_id  = var.template.guest_id
  firmware  = var.template.firmware
  scsi_type = var.template.scsi_type

  network_interface {
    network_id   = var.network_id
    adapter_type = "vmxnet3"
  }

  # Linked clones must keep the template's disk size
  disk {
    label            = "disk0"
    size             = var.template.disk_size
    thin_provisioned = var.template.disk_thin
  }

  clone {
    template_uuid = var.template.id
    linked_clone  = true
  }

  # A new worker_template only applies to NEW workers. Running ones keep the
  # template they were cloned from (they are linked clones of its snapshot).
  lifecycle {
    ignore_changes = [clone]
  }

  # cloud-init (VMware guestinfo datasource) sets the hostname. No network config
  # means DHCP on the first NIC from the head node's dnsmasq, and hpc-dhcp-refresh
  # re-registers the real name in DNS.
  extra_config = {
    "guestinfo.metadata" = base64encode(yamlencode({
      "instance-id"    = local.names[count.index]
      "local-hostname" = local.names[count.index]
    }))
    "guestinfo.metadata.encoding" = "base64"
    "guestinfo.userdata" = base64encode(join("\n", ["#cloud-config", yamlencode({
      users = [{
        name                = var.site.admin_user
        groups              = ["wheel"]
        ssh_authorized_keys = compact([var.site.ssh_pubkey])
      }]
      disable_root        = false
      ssh_authorized_keys = [var.head_root_pubkey] # top-level keys go to root
      package_upgrade     = false
    })]))
    "guestinfo.userdata.encoding" = "base64"
  }

  # No gateway on the cluster VLAN. Slurm registration is the health check.
  wait_for_guest_net_routable = false
  wait_for_guest_net_timeout  = 0
}

output "names" {
  value = vsphere_virtual_machine.worker[*].name
}
