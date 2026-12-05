# Site-wide values, shared by every cluster (symlinked). CHANGE the inventory names to match vCenter.
datacenter     = "wren-craft.net"
datastore      = "Templates"
resource_pool  = "Virtual Cluster Hosts/Resources"

base_template   = "alma98-template"
worker_template = "hpc-worker-image-v3"

admin_user          = "wren"
operator_ssh_pubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICxeSu+/uZt/UVdn2ExkBKUTLRZv3x0KZMa8U4IuZf5D wren-craft\\wren.adm@wren-w11"
