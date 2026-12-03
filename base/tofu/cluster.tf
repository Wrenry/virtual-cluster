# The cluster root, identical for every cluster (symlinked into clusters/<team>/cluster.N/).
# Everything that differs between clusters is in that directory's cluster.yml,
# and the live worker requests are in its requests.auto.tfvars.json.

variable "requests" {
  description = "Live worker requests, keyed by four-digit request ID. Edited by the request scripts."
  type = map(object({
    class = string
    count = number
  }))
  default = {}

  validation {
    condition     = alltrue([for id in keys(var.requests) : can(regex("^[0-9]{4}$", id))])
    error_message = "Request IDs must be four digits, e.g. 0001."
  }
}

locals {
  cluster = yamldecode(file("${path.module}/cluster.yml"))
  name    = local.cluster.cluster_name

  requested_vcpu = sum(concat([0], [for r in var.requests : r.count * try(local.cluster.classes[r.class].vcpu, 0)]))
  requested_mem  = sum(concat([0], [for r in var.requests : r.count * try(local.cluster.classes[r.class].mem_gb, 0)]))
}

data "vsphere_network" "cluster" {
  name          = local.cluster.network.portgroup
  datacenter_id = data.vsphere_datacenter.dc.id
}

data "vsphere_virtual_machine" "worker_template" {
  count         = length(var.requests) > 0 ? 1 : 0
  name          = var.worker_template
  datacenter_id = data.vsphere_datacenter.dc.id
}

resource "vsphere_folder" "cluster" {
  path          = "${var.folder}/${local.name}"
  type          = "vm"
  datacenter_id = data.vsphere_datacenter.dc.id
}

# Refuses the plan when the requests don't fit the cluster's pool or classes.
resource "terraform_data" "pool_guard" {
  input = var.requests

  lifecycle {
    precondition {
      condition     = alltrue([for r in var.requests : contains(keys(local.cluster.classes), r.class)])
      error_message = "Each request's class must be one of: ${join(", ", keys(local.cluster.classes))}."
    }
    precondition {
      condition     = alltrue([for r in var.requests : r.count >= 1 && r.count <= try(local.cluster.classes[r.class].max_nodes, 0)])
      error_message = "Each request's count must be between 1 and its class's max_nodes."
    }
    precondition {
      condition     = local.requested_vcpu <= local.cluster.pool.vcpu_cap && local.requested_mem <= local.cluster.pool.mem_gb_cap
      error_message = "Requests total ${local.requested_vcpu} vCPU / ${local.requested_mem} GB, over the pool of ${local.cluster.pool.vcpu_cap} vCPU / ${local.cluster.pool.mem_gb_cap} GB."
    }
  }
}

module "head" {
  source = "../../../modules/vsphere/head"

  name               = "${local.name}-head"
  folder             = vsphere_folder.cluster.path
  site               = local.site
  template           = local.base_template
  cluster_network_id = data.vsphere_network.cluster.id

  vcpu    = try(local.cluster.head.vcpu, 4)
  mem_mb  = try(local.cluster.head.mem_mb, 6144)
  data_gb = try(local.cluster.head.data_gb, 300)

  # Static MACs from the cluster index, in vSphere's manual range
  mac_mgmt    = format("00:50:56:00:%02x:01", local.cluster.cluster_index)
  mac_cluster = format("00:50:56:00:%02x:02", local.cluster.cluster_index)

  mgmt_ip      = local.cluster.head.mgmt_ip
  mgmt_gateway = var.mgmt_gateway
  dns_servers  = var.dns_servers
  dns_domain   = var.dns_domain
  cluster_ip   = local.cluster.network.head_ip
  cluster_cidr = local.cluster.network.subnet
}

module "workers" {
  source     = "../../../modules/vsphere/worker"
  for_each   = var.requests
  depends_on = [terraform_data.pool_guard]

  prefix     = "${local.name}-${each.value.class}-${each.key}"
  node_count = each.value.count
  class      = local.cluster.classes[each.value.class]
  folder     = vsphere_folder.cluster.path
  site       = local.site
  network_id = data.vsphere_network.cluster.id
  template = {
    id        = data.vsphere_virtual_machine.worker_template[0].id
    guest_id  = data.vsphere_virtual_machine.worker_template[0].guest_id
    firmware  = data.vsphere_virtual_machine.worker_template[0].firmware
    scsi_type = data.vsphere_virtual_machine.worker_template[0].scsi_type
    disk_size = data.vsphere_virtual_machine.worker_template[0].disks[0].size
    disk_thin = data.vsphere_virtual_machine.worker_template[0].disks[0].thin_provisioned
  }
}

output "head" {
  value = module.head.name
}

output "workers" {
  value = { for id, m in module.workers : id => m.names }
}

output "pool_used" {
  value = "${local.requested_vcpu}/${local.cluster.pool.vcpu_cap} vCPU, ${local.requested_mem}/${local.cluster.pool.mem_gb_cap} GB"
}
