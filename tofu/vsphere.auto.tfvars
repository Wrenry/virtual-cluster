# Shared by tofu/base, tofu/image and tofu/worker (each symlinks this file).
# CHANGE the inventory names to match vCenter.
datacenter        = "Datacenter"
datastore         = "c240-lun0"
resource_pool     = "c240/Resources/hpc"
folder            = "hpc"
mgmt_portgroup    = "vlan202-mgmt"
cluster_portgroup = "wl-net"

admin_user          = "wren"
operator_ssh_pubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAICxeSu+/uZt/UVdn2ExkBKUTLRZv3x0KZMa8U4IuZf5D wren-craft\\wren.adm@wren-w11"
