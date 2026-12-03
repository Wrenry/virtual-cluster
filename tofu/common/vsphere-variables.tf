# Inventory names. Set them in vsphere.auto.tfvars at the repo's tofu/ level
# (symlinked into each root module), or override per module.

variable "datacenter" {
  type        = string
  description = "vCenter datacenter name"
}

variable "datastore" {
  type        = string
  description = "VMFS datastore on the iSCSI LUN"
}

variable "resource_pool" {
  type        = string
  description = "Resource pool inventory path, e.g. c240.example.net/Resources/hpc"
}

variable "folder" {
  type        = string
  description = "VM folder relative to the datacenter, e.g. hpc"
  default     = "hpc"
}

variable "mgmt_portgroup" {
  type        = string
  description = "Distributed port group on the management VLAN (202)"
}

variable "cluster_portgroup" {
  type        = string
  description = "Distributed port group tagged with the cluster VLAN (50)"
  default     = "dvpg-hpc-050"
}

variable "template" {
  type        = string
  description = "Name or inventory path of the source template (or VM) to clone"
}

variable "admin_user" {
  type    = string
  default = "wren"
}

variable "operator_ssh_pubkey" {
  type = string
}
