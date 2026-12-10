# A worker set root, identical for every set (symlinked into clusters/<team>/cluster.N/).
# The set's name comes from its directory: cluster.1 -> c1. It uses the team's
# VLAN and head node (../team.yml), and its own classes, pool and requests
# (cluster.yml, requests.auto.tfvars.json). Workers go in a folder per set,
# <vcenter_folder>/hpc/workload/cN, which this root creates inside the premade
# (not backed up) workload folder. That is the only folder OpenTofu ever creates.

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
  team       = yamldecode(file("${path.module}/../team.yml"))
  set        = yamldecode(file("${path.module}/cluster.yml"))
  set_dir    = basename(abspath(path.module))
  set_folder = "Cluster-${trimprefix(local.set_dir, "cluster.")}"
  set_name   = "c${trimprefix(local.set_dir, "cluster.")}"
  prefix     = "${local.team.team_name}-${local.set_name}"
  team_site  = merge(local.site, { datastore_id = data.vsphere_datastore.team.id, resource_pool_id = vsphere_resource_pool.set.id })

  requested_vcpu = sum(concat([0], [for r in var.requests : r.count * try(local.set.classes[r.class].vcpu, 0)]))
  requested_mem  = sum(concat([0], [for r in var.requests : r.count * try(local.set.classes[r.class].mem_gb, 0)]))
}

data "vsphere_datastore" "team" {
  name          = local.team.datastore
  datacenter_id = data.vsphere_datacenter.dc.id
}

data "vsphere_network" "team" {
  name          = local.team.network.portgroup
  datacenter_id = data.vsphere_datacenter.dc.id
}

data "vsphere_virtual_machine" "worker_template" {
  count         = length(var.requests) > 0 ? 1 : 0
  name          = try(local.set.worker_template, local.team.worker_template, var.worker_template)
  datacenter_id = data.vsphere_datacenter.dc.id
}

# Read-only lookup: fails the plan if the premade folder is missing
data "vsphere_folder" "workload" {
  path = "/${var.datacenter}/vm/${local.team.vcenter_folder}/HPC/Clusters"
}

# This set's own folder inside workload. tofu destroy removes it after the workers.
resource "vsphere_folder" "set" {
  path          = "${trimprefix(data.vsphere_folder.workload.path, "/${var.datacenter}/vm/")}/${local.set_folder}"
  type          = "vm"
  datacenter_id = data.vsphere_datacenter.dc.id
}

# This set's own pool, a child of the cluster's root pool. Workers fully
# reserve their RAM, so a non-expandable pool makes ESXi refuse to power on
# anything past the set's mem_gb_cap.
resource "vsphere_resource_pool" "set" {
  name                    = "${basename(local.team.vcenter_folder)}-${local.set_folder}"
  parent_resource_pool_id = local.site.resource_pool_id
  memory_reservation      = local.set.pool.mem_gb_cap * 1024
  memory_expandable       = false
}

# Refuses the plan when the requests don't fit this set's pool or classes.
resource "terraform_data" "pool_guard" {
  input = var.requests

  lifecycle {
    precondition {
      condition     = length(var.requests) == 0 || can(regex("^ssh-", local.head_root_pubkey))
      error_message = "Set head.root_pubkey in team.yml (cat /root/.ssh/id_ed25519.pub on the head node) before adding workers."
    }
    precondition {
      condition     = can(regex("^cluster\\.[0-9]+$", local.set_dir))
      error_message = "Worker set directories must be named cluster.N (got ${local.set_dir})."
    }
    precondition {
      condition     = alltrue([for r in var.requests : contains(keys(local.set.classes), r.class)])
      error_message = "Each request's class must be one of: ${join(", ", keys(local.set.classes))}."
    }
    precondition {
      condition     = alltrue([for r in var.requests : r.count >= 1 && r.count <= try(local.set.classes[r.class].max_nodes, 0)])
      error_message = "Each request's count must be between 1 and its class's max_nodes."
    }
    precondition {
      condition     = local.requested_vcpu <= local.set.pool.vcpu_cap && local.requested_mem <= local.set.pool.mem_gb_cap
      error_message = "Requests total ${local.requested_vcpu} vCPU / ${local.requested_mem} GB, over this set's pool of ${local.set.pool.vcpu_cap} vCPU / ${local.set.pool.mem_gb_cap} GB."
    }
  }
}

module "workers" {
  source     = "../../../modules/vsphere/worker"
  for_each   = var.requests
  depends_on = [terraform_data.pool_guard]

  prefix           = "${local.prefix}-${each.value.class}-${each.key}"
  node_count       = each.value.count
  class            = local.set.classes[each.value.class]
  folder           = vsphere_folder.set.path
  head_root_pubkey = local.head_root_pubkey
  site             = local.team_site
  network_id       = data.vsphere_network.team.id
  template = {
    id        = data.vsphere_virtual_machine.worker_template[0].id
    guest_id  = data.vsphere_virtual_machine.worker_template[0].guest_id
    firmware  = data.vsphere_virtual_machine.worker_template[0].firmware
    scsi_type = data.vsphere_virtual_machine.worker_template[0].scsi_type
    disk_size = data.vsphere_virtual_machine.worker_template[0].disks[0].size
    disk_thin = data.vsphere_virtual_machine.worker_template[0].disks[0].thin_provisioned
  }
}

output "folder" {
  value = vsphere_folder.set.path
}

output "set" {
  value = local.prefix
}

output "workers" {
  value = { for id, m in module.workers : id => m.names }
}

output "pool_used" {
  value = "${local.requested_vcpu}/${local.set.pool.vcpu_cap} vCPU, ${local.requested_mem}/${local.set.pool.mem_gb_cap} GB"
}


variable "test_head_root_pubkey" {
  type        = string
  default     = ""
  description = "Tests only: stands in for team.yml head.root_pubkey"
}

locals {
  head_root_pubkey = var.test_head_root_pubkey != "" ? var.test_head_root_pubkey : try(local.team.head.root_pubkey, "")
}
