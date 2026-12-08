# Offline checks for a team root (no vCenter). From clusters/<TEAM>:
#   tofu test -test-directory=../../base/tofu/tests/team
# Expected names come from this team's team.yml, so it works for any team.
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
    condition     = module.head.name == "${local.team.team_name}-head"
    error_message = "head name wrong: ${module.head.name}"
  }
  assert {
    condition     = output.folder == "${local.team.vcenter_folder}/HPC/HeadNode"
    error_message = "folder wrong: ${output.folder}"
  }
}
