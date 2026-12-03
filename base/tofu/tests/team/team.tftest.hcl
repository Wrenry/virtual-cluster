# Offline checks for a team root (no vCenter). From clusters/lab:
#   tofu test -test-directory=../../base/tofu/tests/team
mock_provider "vsphere" {}

override_data {
  target = data.vsphere_virtual_machine.base_template
  values = {
    id    = "tmpl-uuid", guest_id = "rhel9_64Guest", scsi_type = "pvscsi"
    disks = [{ size = 40, thin_provisioned = true, eagerly_scrub = false, label = "disk0", unit_number = 0 }]
  }
}

run "head" {
  command = plan
  assert {
    condition     = module.head.name == "lab-head"
    error_message = "head name wrong"
  }
  assert {
    condition     = vsphere_folder.team.path == "hpc/lab"
    error_message = "folder wrong"
  }
}
