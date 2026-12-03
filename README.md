# virtual-cluster

An elastic, virtual HPC cluster built with OpenTofu, Ansible and Slurm. Worker VMs are cloned on request, join Slurm on their own, run a job, and are torn down when the administrator is done with them.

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
classes.yml        # single source of truth: pool caps, network, worker size classes
tofu/common/       # shared vSphere provider, inventory lookups and variables (symlinked into each module)
tofu/vsphere.auto.tfvars  # vCenter inventory names, shared by every module
tofu/base/         # the head node VM
tofu/image/        # golden worker image builder VM
tofu/worker/       # linked-clone workers, one workspace per request
ansible/           # site.yml and roles: storage, repo, base, dnsmasq, nfs, slurm
repo/packages.txt  # offline repo manifest
image/             # golden worker image (in progress)
workloads/         # workload profiles (in progress)
bin/control/       # push-kit, build-repo
bin/head/          # pull-kit
jobs/              # benchmark sbatch files (in progress)
```

## Worker classes

Defined in `classes.yml`. Each class is a Slurm partition, and workers join it as dynamic nodes with the class name as a feature.

| Class | vCPU | Memory | Max nodes |
| --- | --- | --- | --- |
| xs | 2 | 2 GB | 8 |
| s | 4 | 4 GB | 4 |
| m | 8 | 8 GB | 2 |
| l | 16 | 16 GB | 1 |

1 GB per vCPU, and every class fills the same 16 vCPU / 16 GB pool, which is what 48 GB leaves after ESXi, vCenter and the head node. Worker memory is fully reserved, so ESXi refuses to power on a worker that doesn't fit. `l` is bigger than one 14-core socket, so it gets 2 virtual sockets x 8 cores to match the host's NUMA layout.

## Usage

### 1. Build the offline repo (control VM)

Slurm is built from source RPMs with PMIx support (the EPEL package is outdated):

```bash
rpmbuild -ta slurm-<version>.tar.bz2 --with pmix
```

Then stage everything in `repo/packages.txt`, with all dependencies, plus the Slurm RPMs:

```bash
bin/control/build-repo
```

### 2. Send the config kit (control VM)

```bash
bin/control/push-kit          # config only
bin/control/push-kit --repo   # config plus the offline repo
```

### 3. Apply it (head node)

```bash
~/virtual-cluster/bin/head/pull-kit
ansible-playbook -c local -i localhost, ~/virtual-cluster/ansible/site.yml --ask-become-pass
```

`pull-kit` syncs the config into `~/virtual-cluster` and, when the disc carries one, copies the offline repo to `/srv/nfs/apps/repo`. A second playbook run should report `changed=0`.

## vSphere setup (one time)

1. Fill in `tofu/vsphere.auto.tfvars` with the datacenter, datastore, resource pool, folder and distributed port group names (`dvpg-mgmt-202` and `dvpg-hpc-050` on `hpc-vds`). A port group name must be unique in the datacenter, so remove any leftover standard port group with the same name. Create the `hpc` and `hpc/workers` VM folders.
2. Make an AlmaLinux 9.8 template with `cloud-init` and `open-vm-tools`, and set its name in `tofu/base/head.auto.tfvars` and `tofu/image/image.auto.tfvars`. OpenTofu passes cloud-init its settings through the VMware guestinfo datasource (`guestinfo.metadata` and `guestinfo.userdata`).
3. For `push-kit`: enable HTTP datastore access on vCenter, and create the `hpc-kit` folder on the datastore. The head node VM gets an empty CD drive from OpenTofu.
4. On the control VM, `tofu init` each module. Without registry access, put `vmware/vsphere` 2.15.x in a filesystem mirror.

### Golden image and workers

```bash
cd tofu/image && tofu apply              # builder VM at 172.16.50.5
# on the head node: ansible-playbook -i ansible/inventory/image.ini ansible/image.yml ansible/seal.yml
# in vCenter: take ONE snapshot of the powered-off image (linked clones come from it)
tofu state rm vsphere_virtual_machine.image   # keep the image when this module is reused

cd ../worker
tofu workspace new xs-0001
tofu apply -var class=xs -var request_id=0001 -var node_count=4
tofu destroy -var class=xs -var request_id=0001 -var node_count=4
```

## Ansible roles

| Role | What it sets up |
| --- | --- |
| `storage` | Data disk on `/srv/nfs` with `home`, `apps` and `scratch` |
| `repo` | `hpc-local` dnf repo; with `hpc_offline_only: true` (default) the online repos are turned off |
| `base` | chrony for the cluster VLAN, firewalld zones, `ip_forward=0` |
| `dnsmasq` | Static-lease DHCP and DNS on the cluster VLAN |
| `nfs` | Exports `home`, `apps` and `scratch` to the cluster VLAN |
| `slurm` | Fixed IDs for munge and slurm, munge, MariaDB, slurmdbd, slurmctld (configless) |

## Secrets

Nothing secret is stored in this repository.

- The vCenter credentials (`VSPHERE_SERVER`, `VSPHERE_USER`, `VSPHERE_PASSWORD` for the least-privilege `tofu@vsphere.local` account) live in `~/.tofu-env` on the control VM. Both OpenTofu and `push-kit` read them.
- The munge key and the accounting database password are generated on the head node and never leave it.
- OpenTofu state (`*.tfstate`) is git-ignored. Back it up separately.

## Status

Working on the Proxmox lab: head node, offline repo, Slurm controller and accounting, air-gap test passed.

Ported to vSphere (not yet applied against vCenter). Next: head node on the C240, golden image, worker smoke test, deploy and teardown scripts, MPI benchmarks, monitoring.
