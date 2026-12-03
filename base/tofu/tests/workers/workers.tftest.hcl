# Offline checks for a worker set root (no vCenter). From clusters/lab/cluster.1:
#   tofu test -test-directory=../../../base/tofu/tests/workers
# The name and pool asserts assume the lab team's cluster.1.
mock_provider "vsphere" {}

override_data {
  target = data.vsphere_virtual_machine.base_template
  values = {
    id    = "tmpl-uuid", guest_id = "rhel9_64Guest", scsi_type = "pvscsi"
    disks = [{ size = 40, thin_provisioned = true, eagerly_scrub = false, label = "disk0", unit_number = 0 }]
  }
}

override_data {
  target = data.vsphere_virtual_machine.worker_template
  values = {
    id    = "tmpl-uuid", guest_id = "rhel9_64Guest", scsi_type = "pvscsi"
    disks = [{ size = 40, thin_provisioned = true, eagerly_scrub = false, label = "disk0", unit_number = 0 }]
  }
}

run "fits" {
  command = plan
  variables {
    requests = { "0001" = { class = "xs", count = 4 }, "0002" = { class = "m", count = 1 } }
  }
  assert {
    condition     = output.pool_used == "16/16 vCPU, 16/16 GB"
    error_message = "pool math wrong: ${output.pool_used}"
  }
  assert {
    condition     = module.workers["0001"].names[3] == "lab-c1-xs-0001-004"
    error_message = "naming wrong"
  }
  assert {
    condition     = vsphere_folder.set.path == "hpc/lab/c1"
    error_message = "folder wrong"
  }
}

run "l_naming" {
  command = plan
  variables {
    requests = { "0003" = { class = "l", count = 1 } }
  }
  assert {
    condition     = module.workers["0003"].names == ["lab-c1-l-0003-001"]
    error_message = "l naming wrong"
  }
}

run "over_pool" {
  command = plan
  variables {
    requests = { "0001" = { class = "l", count = 1 }, "0002" = { class = "xs", count = 1 } }
  }
  expect_failures = [terraform_data.pool_guard]
}

run "bad_class" {
  command = plan
  variables {
    requests = { "0001" = { class = "xl", count = 1 } }
  }
  expect_failures = [terraform_data.pool_guard]
}

run "empty" {
  command = plan
  assert {
    condition     = output.pool_used == "0/16 vCPU, 0/16 GB"
    error_message = "empty wrong"
  }
}
