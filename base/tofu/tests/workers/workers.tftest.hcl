# Offline checks for a cluster root (no vCenter). From clusters/<TEAM>/cluster.N:
#   tofu test -test-directory=../../../base/tofu/tests/workers
# Names and pool numbers come from team.yml and cluster.yml, so it works for any
# team and cluster. over_pool assumes the 16/16 lab pool (l x1 + xs x1 = 18 > 16).
mock_provider "vsphere" {}

variables {
  test_head_root_pubkey = "ssh-ed25519 AAAAC3NzaC1lZDI1NTE5AAAAITESTONLYKEY test"
}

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
    condition = output.pool_used == format("%d/%d vCPU, %d/%d GB",
      sum(concat([0], [for r in values(var.requests) : r.count * local.set.classes[r.class].vcpu])),
      local.set.pool.vcpu_cap,
      sum(concat([0], [for r in values(var.requests) : r.count * local.set.classes[r.class].mem_gb])),
    local.set.pool.mem_gb_cap)
    error_message = "pool math wrong: ${output.pool_used}"
  }
  assert {
    condition     = module.workers["0001"].names[3] == "${local.prefix}-xs-0001-004"
    error_message = "naming wrong"
  }
  assert {
    condition     = output.folder == "${local.team.vcenter_folder}/HPC/Clusters/${local.set_folder}"
    error_message = "folder wrong: ${output.folder}"
  }
}

run "l_naming" {
  command = plan
  variables {
    requests = { "0003" = { class = "l", count = 1 } }
  }
  assert {
    condition     = module.workers["0003"].names == ["${local.prefix}-l-0003-001"]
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
  variables {
    requests = {}
  }
  assert {
    condition     = output.pool_used == "0/${local.set.pool.vcpu_cap} vCPU, 0/${local.set.pool.mem_gb_cap} GB"
    error_message = "empty wrong: ${output.pool_used}"
  }
}

run "workers_need_head_key" {
  command = plan
  variables {
    test_head_root_pubkey = "not-a-key"
    requests              = { "0001" = { class = "xs", count = 1 } }
  }
  expect_failures = [terraform_data.pool_guard]
}
