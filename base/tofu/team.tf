# The team root, identical for every team (symlinked into clusters/<team>/).
# A team owns one head node (slurmctld, DHCP/DNS, NFS) on its own VLAN.
# Its worker sets live in clusters/<team>/cluster.N/, each with its own state.
# <vcenter_folder>/hpc/headnode is premade in vCenter (and backed up); the head
# node goes there. OpenTofu creates no folders here.

locals {
  team = yamldecode(file("${path.module}/team.yml"))
  name = local.team.team_name
}

data "vsphere_network" "team" {
  name          = local.team.network.portgroup
  datacenter_id = data.vsphere_datacenter.dc.id
}

# Read-only lookup: fails the plan if the premade folder is missing
data "vsphere_folder" "headnode" {
  path = "/${var.datacenter}/vm/${local.team.vcenter_folder}/hpc/headnode"
}

module "head" {
  source = "../../modules/vsphere/head"

  name               = "${local.name}-head"
  folder             = trimprefix(data.vsphere_folder.headnode.path, "/${var.datacenter}/vm/")
  site               = local.site
  template           = local.base_template
  cluster_network_id = data.vsphere_network.team.id

  vcpu    = try(local.team.head.vcpu, 4)
  mem_mb  = try(local.team.head.mem_mb, 6144)
  data_gb = try(local.team.head.data_gb, 300)

  # Static MACs from the team index, in vSphere's manual range
  mac_mgmt    = format("00:50:56:00:%02x:01", local.team.team_index)
  mac_cluster = format("00:50:56:00:%02x:02", local.team.team_index)

  mgmt_ip      = local.team.head.mgmt_ip
  mgmt_gateway = var.mgmt_gateway
  dns_servers  = var.dns_servers
  dns_domain   = var.dns_domain
  cluster_ip   = local.team.network.head_ip
  cluster_cidr = local.team.network.subnet
}

output "head" {
  value = module.head.name
}

output "folder" {
  value = trimprefix(data.vsphere_folder.headnode.path, "/${var.datacenter}/vm/")
}
