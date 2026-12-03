# Backlog

Features and changes planned for the project. Each item has the goal, whether it's feasible, a sketch of how, and any open questions. Move an item to **Done** with its PR number once it ships.

## Planned

### 1. Use the existing vCenter folder layout

**Goal:** worker and head node VMs go into the folder structure that already exists in vCenter. OpenTofu adds only the folders it needs (for example a `workers` folder) under an existing parent, and never owns or changes the parent.

**Feasible:** yes.
- Look up the existing parent with the `vsphere_folder` data source, so it's read-only to OpenTofu. A missing or misspelled parent then fails the plan instead of creating a stray folder.
- `team.yml` gets the parent path per team (for example `folders.parent: Teams/Team A/HPC`). The team root creates `<parent>/<team>-head` or puts the head node in the parent directly, and each worker set root creates `<parent>/workers/cN` (or another name we agree on).
- `tofu destroy` on a worker set removes only its own folder, which has to be empty of VMs first (OpenTofu destroys the VMs before the folder).
- The `tofu@vsphere.local` role needs Folder > Create folder and Delete folder on the parent, propagated, and nothing above it.

**Open questions:**
- The existing folder paths, per team or shared.
- Where head nodes go: their own folder, or the team's existing folder?
- The name for the worker folder.

### 2. One resource pool per worker set, with reserved capacity

**Goal:** each worker set gets exactly the capacity its team asked for, and no other team can take it. When vSphere refuses to create or power on something because the reservation can't be met, that refusal is the sign that the hardware is oversubscribed.

**Feasible:** yes.
- Each worker set root creates a `vsphere_resource_pool` under the site pool, with `memory_expandable = false` and `cpu_expandable = false`:
  - `memory_reservation` = the set's `pool.mem_gb_cap` plus per-VM overhead headroom (about 100 MB per possible worker). Without the headroom the last worker fails to power on even when the set is within its cap.
  - `cpu_reservation` = `pool.vcpu_cap` x a MHz-per-vCPU value from `site.auto.tfvars` (2600 MHz on the C240's E5-2690 v4).
  - Limits equal to the reservations, if a team must never burst past what it asked for.
- **Admission control does the gatekeeping.** Creating the pool fails if the parent can't reserve that much. That happens at **worker-set creation time**, which is the earliest and clearest "oversubscribed" signal. Workers already carry full memory reservations, so a worker that doesn't fit the set's pool also won't power on.
- The `pool_guard` check in OpenTofu stays as the friendly error before vSphere gets involved.
- **Trade-off:** reserved capacity is held even while the set has no workers running, so other teams can't use it. That's the "exactly what they asked for" guarantee. The alternative is to size the pool to the live requests, which lets capacity return when idle but gives no guarantee.
- On the single C240 (a standalone host) resource pools work without DRS. In a vSphere cluster they need DRS, which needs a licence that includes it.

**Open questions:**
- Should reservations be held while a set is idle (guaranteed), or follow the live requests?
- Should CPU have limits too, or only reservations?

## Done

- Port to vSphere (#1).
- Restructure for teams: one head node, many worker sets (#3).
