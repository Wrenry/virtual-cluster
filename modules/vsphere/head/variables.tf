variable "name" {
  type = string
}

variable "folder" {
  type = string
}

variable "site" {
  description = "resource_pool_id, datastore_id, mgmt_network_id, admin_user, ssh_pubkey"
  type = object({
    resource_pool_id = string
    datastore_id     = string
    mgmt_network_id  = string
    admin_user       = string
    ssh_pubkey       = string
  })
}

variable "template" {
  type = object({
    id        = string
    guest_id  = string
    firmware  = string
    scsi_type = string
    disk_size = number
    disk_thin = bool
  })
}

variable "cluster_network_id" {
  type = string
}

variable "vcpu" {
  type = number
}

variable "mem_mb" {
  type = number
}

variable "data_gb" {
  type = number
}

variable "mac_mgmt" {
  type = string
}

variable "mac_cluster" {
  type = string
}

variable "mgmt_ip" {
  type = string
}

variable "mgmt_gateway" {
  type = string
}

variable "dns_servers" {
  type = list(string)
}

variable "dns_domain" {
  type = string
}

variable "cluster_ip" {
  type = string
}

variable "cluster_cidr" {
  type        = string
  description = "Cluster subnet, for the prefix length"
}
