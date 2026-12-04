# virtual-cluster

An elastic, virtual HPC cluster built with OpenTofu, Ansible and Slurm. Each team has one head node that runs several worker sets (separate workloads, each with its own Slurm partitions). Worker VMs are cloned on request, join Slurm on their own, run a job, and are torn down when the administrator is done with them.

This repository is the **lab build** on a single Cisco C240 M4 (2 x Xeon E5-2690 v4, 48 GB, 2 TB iSCSI LUN) running ESXi 8.0.3 with a tiny vCenter on the host. The lab runs AlmaLinux 9.8 (production will be RHEL 9) and is built to behave like an **air-gapped site**, so every package comes from an offline repo carried in on a virtual CD. The earlier Proxmox (HP Z620) version of the lab is in the git history before the vSphere port.

## How it fits together

| Machine | Role | Networks |
| --- | --- | --- |
| Control VM (on Proxmox) | Runs OpenTofu against vCenter and builds the config kit and offline repo. The only machine with internet and the only one with vCenter credentials. | Management (VLAN 202) |
| Head node | slurmctld, slurmdbd, MariaDB, munge, DHCP/DNS (dnsmasq), NTP (chrony), NFS | Management (VLAN 202) and cluster (VLAN 50) |
| Workers | Linked clones running slurmd as dynamic nodes, one partition per size class | Cluster (VLAN 50) only, no gateway |

The control VM **never connects to the head node**. Configuration and packages reach it on an ISO that is uploaded to the datastore and attached to its CD drive through the vCenter REST API (the "config kit").

## Repository layout

```
base/
  ansible/           # head node (site.yml) and golden image (image.yml, seal.yml) roles
  head/              # pull-kit, runs on the head node (rides on the kit ISO)
  image/             # OpenTofu root for the golden image builder, shared by all teams
  jobs/              # benchmark sbatch files (in progress)
  repo/              # offline repo manifests
  scripts/           # push-kit, build-repo (control VM); team and worker-set scripts to come
  tofu/              # files every team and worker set shares (symlinked):
    versions.tf providers.tf site.tf site.auto.tfvars
    team.tf          #   team root: head node
    workers.tf       #   worker set root: set folder under workload, workers per request, pool guard
    tests/           #   offline tofu tests (mock provider)
modules/vsphere/
  head/  worker/  image/
clusters/<team>/                 # team root: one head node, one VLAN, one Slurm controller
  team.yml                       #   name, vCenter folder, index, VLAN, port group, subnet, head node settings
  versions.tf providers.tf site.tf site.auto.tfvars team.tf -> ../../base/tofu/...
  cluster.N/                     # worker set root: a separate workload with its own state
    cluster.yml                  #   pool and classes
    requests.auto.tfvars.json    #   live worker requests
    versions.tf providers.tf site.tf site.auto.tfvars workers.tf -> ../../../base/tofu/...
```

Each directory holds only its YAML (and, for a worker set, its request list) plus relative symlinks, so creating a team or a worker set is a matter of writing one or two files and the links (the scripts will do this). There is one OpenTofu state per team (the head node) and one per worker set.

## Naming

| Thing | Pattern | Lab example |
| --- | --- | --- |
| Head node folder (premade, backed up) | `<vcenter_folder>/hpc/headnode` | `lab/hpc/headnode` |
| Head node | `<team>-head` | `lab-head` |
| Worker set | `cluster.N` directory, set name `cN` | `c1` |
| Worker set folder (created by OpenTofu inside the premade `workload`, not backed up) | `<vcenter_folder>/hpc/workload/cN` | `lab/hpc/workload/c1` |
| Worker | `<team>-cN-<class>-<request>-<node>` | `lab-c1-xs-0001-001` |
| Slurm cluster | `<team>` | `lab` |
| Slurm partition | `cN-<class>` | `c1-xs` |
| Slurm node feature | `cN_<class>` (dynamic nodes start with `slurmd -Z --conf "Feature=c1_xs"`) | `c1_xs` |

`team_index` in `team.yml` must be unique per site: it sets the head node's static MACs (`00:50:56:00:<index>:01` and `:02`). All of a team's worker sets share its VLAN; workloads are kept apart by Slurm partitions.

## Worker classes (lab team, cluster.1)

Defined per worker set in `cluster.yml`. Each class becomes a partition `cN-<class>`.

| Class | vCPU | Memory | Max nodes |
| --- | --- | --- | --- |
| xs | 2 | 2 GB | 8 |
| s | 4 | 4 GB | 4 |
| m | 8 | 8 GB | 2 |
| l | 16 | 16 GB | 1 |

1 GB per vCPU, and every class fills the same 16 vCPU / 16 GB pool, which is what the C240's 48 GB leaves after ESXi, vCenter and the head node. Worker memory is fully reserved, so ESXi refuses to power on a worker that doesn't fit, and OpenTofu refuses a plan whose requests add up to more than the set's pool. `l` is bigger than one 14-core socket, so it gets 2 virtual sockets x 8 cores to match the host's NUMA layout.

## vSphere setup (one time)

**Folders are premade.** Each team has this layout in vCenter, and OpenTofu looks the folders up (a missing folder fails the plan). The only folders OpenTofu creates are one per worker set inside `workload`:

```
<team>/
  hpc/
    headnode/   # head nodes; the backup job covers this folder
    workload/   # image builder; backups skip it
      cN/       # one per worker set, created and removed by OpenTofu
```

The `tofu@vsphere.local` role is granted only on these folders (plus the pool, datastore, port groups and templates), so OpenTofu can't place a VM anywhere else. Folder > Create folder and Delete folder are granted on `workload` only.

1. Fill in `base/tofu/site.auto.tfvars`: datacenter, datastore, resource pool, management port group, DNS, and the two template names. Set the team's folder and VLAN port group in `clusters/<team>/team.yml`. Port group names must be unique in the datacenter.
2. Make an AlmaLinux 9.8 template with `cloud-init` and `open-vm-tools` (`base_template`). OpenTofu passes cloud-init its settings through the VMware guestinfo datasource.
3. For `push-kit`: enable HTTP datastore access on vCenter, and create the `hpc-kit` folder on the datastore.
4. `tofu init` in each team directory, each worker set directory and `base/image`. Without registry access, put `vmware/vsphere` 2.15.x in a filesystem mirror.

## Usage

### 1. Build the offline repo (control VM)

Slurm is built from source RPMs with PMIx support (the EPEL package is outdated):

```bash
rpmbuild -ta slurm-<version>.tar.bz2 --with pmix
base/scripts/build-repo
```

### 2. Create the team's head node and send it the kit (control VM)

```bash
cd clusters/lab && tofu apply           # head node
cd ../..
base/scripts/push-kit clusters/lab --repo   # config plus the offline repo
base/scripts/push-kit clusters/lab          # later: config only (re-push after adding a worker set)
```

### 3. Apply it (head node)

```bash
~/virtual-cluster/bin/head/pull-kit
ansible-playbook -c local -i localhost, ~/virtual-cluster/ansible/site.yml --ask-become-pass
```

`pull-kit` syncs the kit into `~/virtual-cluster` and, when the disc carries one, copies the offline repo to `/srv/nfs/apps/repo`. A second playbook run should report `changed=0`.

### 4. Golden image (once per site)

```bash
cd base/image && tofu apply      # builder on the chosen team's VLAN at its image_ip
# on that team's head node: ansible-playbook -i ansible/inventory/image.ini ansible/image.yml ansible/seal.yml
# in vCenter: take ONE snapshot of the powered-off builder; set worker_template in base/tofu/site.auto.tfvars
tofu state rm module.image       # keep the image VM when this root is reused
```

### 5. Workers

Add a request to the worker set's `requests.auto.tfvars.json` and apply; remove it and apply to tear it down. Other requests and other sets are untouched.

```json
{ "requests": { "0001": { "class": "xs", "count": 4 } } }
```

```bash
cd clusters/lab/cluster.1 && tofu apply
```

### Offline tests

```bash
cd clusters/lab && tofu test -test-directory=../../base/tofu/tests/team
cd cluster.1    && tofu test -test-directory=../../../base/tofu/tests/workers
```

## Ansible roles

| Role | What it sets up |
| --- | --- |
| `storage` | Data disk on `/srv/nfs` with `home`, `apps` and `scratch` |
| `repo` | `hpc-local` dnf repo; with `hpc_offline_only: true` (default) the online repos are turned off |
| `base` | chrony for the cluster VLAN, firewalld zones, `ip_forward=0` |
| `dnsmasq` | Static-lease DHCP and DNS on the cluster VLAN |
| `nfs` | Exports `home`, `apps` and `scratch` to the cluster VLAN |
| `slurm` | Fixed IDs for munge and slurm, munge, MariaDB, slurmdbd, slurmctld (configless); partitions for every worker set on the kit |

## Secrets

Nothing secret is stored in this repository.

- The vCenter credentials (`VSPHERE_SERVER`, `VSPHERE_USER`, `VSPHERE_PASSWORD` for the least-privilege `tofu@vsphere.local` account) live in `~/.tofu-env` on the control VM. Both OpenTofu and `push-kit` read them.
- The munge key and the accounting database password are generated on the head node and never leave it.
- OpenTofu state (`*.tfstate`, one per team and one per worker set) is git-ignored. Back it up separately, or move it to a shared backend once several people run clusters.

## Status

Working on the Proxmox lab: head node, offline repo, Slurm controller and accounting, air-gap test passed.

Ported to vSphere and restructured for teams and worker sets (not yet applied against vCenter). Next: bring up team `lab` and worker set `cluster.1` on the C240 (head node, golden image, worker smoke test), then the team and worker-set create/destroy scripts, request deploy/teardown scripts, MPI benchmarks, monitoring.
