variable "name" {
  type = string
}

variable "folder" {
  type = string
}

variable "site" {
  type = object({
    resource_pool_id = string
    datastore_id     = string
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

variable "network_id" {
  type = string
}

variable "mac_address" {
  type        = string
  description = "Static MAC for the builder's NIC (cloud-init matches on it)"
}

variable "ip_cidr" {
  type        = string
  description = "Builder address with prefix, e.g. 172.16.50.5/24"
}

variable "dns_server" {
  type        = string
  description = "The head node's cluster address"
}

variable "dns_domain" {
  type = string
}

variable "head_root_pubkey" {
  type        = string
  description = "Public key of root on the head node; lets it run Ansible on the builder"
}
