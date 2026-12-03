# Golden worker image builder: a full clone on the cluster VLAN at image_ip.
# After ansible/image.yml and ansible/seal.yml it powers off. Then, in vCenter:
# take ONE snapshot (linked clones are made from it), and optionally convert to a template.
# Remove it from OpenTofu state before the next image build: tofu state rm vsphere_virtual_machine.image

variable "head_root_pubkey" {
  type        = string
  description = "Public key of root on the head node; lets it run Ansible on the image builder"
}

variable "image_name" {
  type    = string
  default = "hpc-worker-image-v3"
}

locals {
  image_metadata = {
    "instance-id"    = var.image_name
    "local-hostname" = "hpc-image"
    network = {
      version = 2
      ethernets = {
        cluster = {
          match       = { name = "e*" }
          addresses   = ["${local.cfg.network.image_ip}/24"]
          nameservers = { addresses = [local.cfg.network.head_ip], search = [local.cfg.network.domain] }
        }
      }
    }
  }

  image_userdata = join("\n", ["#cloud-config", yamlencode({
    users = [{
      name                = var.admin_user
      groups              = ["wheel"]
      shell               = "/bin/bash"
      ssh_authorized_keys = [var.operator_ssh_pubkey, var.head_root_pubkey]
    }]
    disable_root    = false
    package_upgrade = false
  })])
}

resource "vsphere_virtual_machine" "image" {
  name             = var.image_name
  folder           = var.folder
  resource_pool_id = data.vsphere_resource_pool.pool.id
  datastore_id     = data.vsphere_datastore.ds.id

  num_cpus             = 2
  num_cores_per_socket = 2
  memory               = 4096
  guest_id             = data.vsphere_virtual_machine.template.guest_id
  firmware             = data.vsphere_virtual_machine.template.firmware
  scsi_type            = data.vsphere_virtual_machine.template.scsi_type

  network_interface {
    network_id   = data.vsphere_network.cluster.id
    adapter_type = "vmxnet3"
  }

  disk {
    label            = "disk0"
    size             = data.vsphere_virtual_machine.template.disks[0].size
    thin_provisioned = true
  }

  clone {
    template_uuid = data.vsphere_virtual_machine.template.id
  }

  extra_config = {
    "guestinfo.metadata"          = base64encode(yamlencode(local.image_metadata))
    "guestinfo.metadata.encoding" = "base64"
    "guestinfo.userdata"          = base64encode(local.image_userdata)
    "guestinfo.userdata.encoding" = "base64"
  }

  # No gateway on the cluster VLAN, so never wait for a routable address
  wait_for_guest_net_routable = false
  wait_for_guest_net_timeout  = 0
}

output "image_name" {
  value = vsphere_virtual_machine.image.name
}
