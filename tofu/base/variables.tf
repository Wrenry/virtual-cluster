variable "head_ip_mgmt" {
  type = string
}

variable "mgmt_gateway" {
  type    = string
  default = "172.16.202.1"
}

variable "dns_servers" {
  type = list(string)
}

variable "dns_domain" {
  type    = string
  default = null
}

variable "head_vcpu" {
  type    = number
  default = 4
}

variable "head_mem_mb" {
  type    = number
  default = 6144
}

variable "head_data_gb" {
  type    = number
  default = 300
}

# Static MACs (vSphere's manual range 00:50:56:00:00:00 - 00:50:56:3F:FF:FF)
# let cloud-init match each NIC exactly, whatever the guest names them.
variable "head_mac_mgmt" {
  type    = string
  default = "00:50:56:00:01:01"
}

variable "head_mac_cluster" {
  type    = string
  default = "00:50:56:00:01:02"
}
