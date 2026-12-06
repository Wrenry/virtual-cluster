variable "prefix" {
  type        = string
  description = "<cluster>-<class>-<request ID>; nodes get -001, -002, ..."
}

variable "node_count" {
  type = number
}

variable "class" {
  description = "One class from cluster.yml"
  type = object({
    vcpu    = number
    mem_gb  = number
    sockets = number
  })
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

variable "network_id" {
  type = string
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
variable "head_root_pubkey" {
  type        = string
  description = "Root public key of the team's head node; cloud-init gives it to root so the head can join the worker"
}
