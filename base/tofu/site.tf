# Site-wide settings and vCenter lookups, the same for every cluster.
# Values live in site.auto.tfvars (symlinked next to this file).

variable "datacenter" {
  type = string
}

variable "datastore" {
  type = string
}

variable "resource_pool" {
  type        = string
  description = "Resource pool inventory path, e.g. c240/Resources/hpc"
}

variable "folder" {
  type        = string
  description = "Parent VM folder; each cluster creates <folder>/<cluster_name> under it"
  default     = "hpc"
}

variable "mgmt_portgroup" {
  type        = string
  description = "Distributed port group on the management VLAN"
}

variable "mgmt_gateway" {
  type = string
}

variable "dns_servers" {
  type = list(string)
}

variable "dns_domain" {
  type    = string
  default = null
}

variable "base_template" {
  type        = string
  description = "AlmaLinux template with cloud-init and open-vm-tools (head node and image builder)"
}

variable "worker_template" {
  type        = string
  description = "Sealed golden worker image (VM or template) with exactly one snapshot"
}

variable "admin_user" {
  type    = string
  default = "wren"
}

variable "operator_ssh_pubkey" {
  type = string
}

data "vsphere_datacenter" "dc" {
  name = var.datacenter
}

data "vsphere_datastore" "ds" {
  name          = var.datastore
  datacenter_id = data.vsphere_datacenter.dc.id
}

data "vsphere_resource_pool" "pool" {
  name          = var.resource_pool
  datacenter_id = data.vsphere_datacenter.dc.id
}

data "vsphere_network" "mgmt" {
  name          = var.mgmt_portgroup
  datacenter_id = data.vsphere_datacenter.dc.id
}

data "vsphere_virtual_machine" "base_template" {
  name          = var.base_template
  datacenter_id = data.vsphere_datacenter.dc.id
}

locals {
  site = {
    resource_pool_id = data.vsphere_resource_pool.pool.id
    datastore_id     = data.vsphere_datastore.ds.id
    mgmt_network_id  = data.vsphere_network.mgmt.id
    admin_user       = var.admin_user
    ssh_pubkey       = var.operator_ssh_pubkey
  }
  base_template = {
    id        = data.vsphere_virtual_machine.base_template.id
    guest_id  = data.vsphere_virtual_machine.base_template.guest_id
    firmware  = data.vsphere_virtual_machine.base_template.firmware
    scsi_type = data.vsphere_virtual_machine.base_template.scsi_type
    disk_size = data.vsphere_virtual_machine.base_template.disks[0].size
    disk_thin = data.vsphere_virtual_machine.base_template.disks[0].thin_provisioned
  }
}
