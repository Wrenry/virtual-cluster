# Shared vSphere provider and inventory lookups.
# Symlinked into tofu/base, tofu/image and tofu/worker so the names live in one place.
# Credentials come from ~/.tofu-env: VSPHERE_SERVER, VSPHERE_USER, VSPHERE_PASSWORD.

terraform {
  required_version = ">= 1.8"
  required_providers {
    vsphere = {
      source  = "vmware/vsphere"
      version = "~> 2.15"
    }
  }
}

provider "vsphere" {}

locals {
  cfg = yamldecode(file("${path.module}/../../classes.yml"))
}

data "vsphere_datacenter" "dc" {
  name = var.datacenter
}

data "vsphere_datastore" "ds" {
  name          = var.datastore
  datacenter_id = data.vsphere_datacenter.dc.id
}

# Standalone host: the pool's inventory path is "<host>/Resources/<pool>"
data "vsphere_resource_pool" "pool" {
  name          = var.resource_pool
  datacenter_id = data.vsphere_datacenter.dc.id
}

data "vsphere_network" "mgmt" {
  name          = var.mgmt_portgroup
  datacenter_id = data.vsphere_datacenter.dc.id
}

data "vsphere_network" "cluster" {
  name          = var.cluster_portgroup
  datacenter_id = data.vsphere_datacenter.dc.id
}

data "vsphere_virtual_machine" "template" {
  name          = var.template
  datacenter_id = data.vsphere_datacenter.dc.id
}
