# Golden worker image builder, shared by every cluster. It is built on one
# cluster's VLAN (var.cluster) so that cluster's head node can run
# base/ansible/image.yml and seal.yml against it. Then, in vCenter, take ONE
# snapshot of the powered-off VM (linked clones come from it), set its name as
# worker_template in base/tofu/site.auto.tfvars, and keep the VM:
#   tofu state rm module.image

variable "cluster" {
  type        = string
  description = "Cluster directory under clusters/, e.g. lab/cluster.1"
  default     = "lab/cluster.1"
}

variable "image_name" {
  type    = string
  default = "hpc-worker-image-v3"
}

variable "head_root_pubkey" {
  type        = string
  description = "Public key of root on that cluster's head node"
}

locals {
  cluster = yamldecode(file("${path.module}/../../clusters/${var.cluster}/cluster.yml"))
}

data "vsphere_network" "cluster" {
  name          = local.cluster.network.portgroup
  datacenter_id = data.vsphere_datacenter.dc.id
}

module "image" {
  source = "../../modules/vsphere/image"

  name             = var.image_name
  folder           = var.folder
  site             = local.site
  template         = local.base_template
  network_id       = data.vsphere_network.cluster.id
  ip_cidr          = "${local.cluster.network.image_ip}/${split("/", local.cluster.network.subnet)[1]}"
  dns_server       = local.cluster.network.head_ip
  dns_domain       = local.cluster.network.domain
  head_root_pubkey = var.head_root_pubkey
}

output "image_name" {
  value = module.image.name
}
