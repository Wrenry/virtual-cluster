# Shared by every cluster, the image builder and the modules (symlinked).
terraform {
  required_version = ">= 1.8"
  required_providers {
    vsphere = {
      source  = "vmware/vsphere"
      version = "~> 2.15"
    }
  }
}
