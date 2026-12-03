# Site-wide values, shared by every cluster (symlinked). CHANGE the inventory names to match vCenter.
datacenter     = "Datacenter"
datastore      = "c240-lun0"
resource_pool  = "c240/Resources/hpc"
folder         = "hpc"
mgmt_portgroup = "dvpg-mgmt-202"
mgmt_gateway   = "172.16.202.1"
dns_servers    = ["172.16.202.4", "172.16.202.5"]
dns_domain     = "wren-craft.net"

base_template   = "alma98-template"
worker_template = "hpc-worker-image-v3"

admin_user          = "wren"
operator_ssh_pubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICxeSu+/uZt/UVdn2ExkBKUTLRZv3x0KZMa8U4IuZf5D wren-craft\\wren.adm@wren-w11"
