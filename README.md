# virtual-cluster

An elastic, virtual HPC cluster built with OpenTofu, Ansible and Slurm. Each team can run several clusters. Worker VMs are cloned on request, join Slurm on their own, run a job, and are torn down when the administrator is done with them.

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
  image/             # OpenTofu root for the golden image builder, shared by all clusters
  jobs/              # benchmark sbatch files (in progress)
  repo/              # offline repo manifests
  scripts/           # push-kit, build-repo (control VM); cluster scripts to come
  tofu/              # files every cluster shares (symlinked into each cluster directory):
    versions.tf      #   OpenTofu and vmware/vsphere versions
    providers.tf     #   vSphere provider
    site.tf          #   site variables and vCenter lookups
    site.auto.tfvars #   site values: datacenter, datastore, pool, mgmt port group, templates
    cluster.tf       #   the cluster root: folder, head node, workers per request, pool guard
    tests/           #   offline tofu tests (mock provider)
modules/vsphere/
  head/  worker/  image/
clusters/<team>/cluster.N/
  cluster.yml                  # what makes this cluster unique: name, VLAN, port group, subnet, pool, classes
  requests.auto.tfvars.json    # live worker requests
  versions.tf providers.tf site.tf site.auto.tfvars cluster.tf -> ../../../base/tofu/...
```

A cluster directory holds only `cluster.yml`, its request list and symlinks, so a new cluster is a copy of those two files plus the links (the cluster scripts will do this). Symlinks are relative, so the repo works wherever it is cloned.

## Naming

| Thing | Pattern | Lab example |
| --- | --- | --- |
| vCenter folder | `<folder>/<cluster_name>` | `hpc/lab-c1` |
| Head node | `<cluster_name>-head` | `lab-c1-head` |
| Worker | `<cluster_name>-<class>-<request>-<node>` | `lab-c1-xs-0001-001` |
| Slurm cluster | `<cluster_name>` | `lab-c1` |

`cluster_index` in `cluster.yml` must be unique per site: it sets the head node's static MACs (`00:50:56:00:<index>:01` and `:02`).

## Worker classes (lab cluster)

Defined per cluster in `cluster.yml`. Each class is a Slurm partition, and workers join it as dynamic nodes with the class name as a feature.

| Class | vCPU | Memory | Max nodes |
| --- | --- | --- | --- |
| xs | 2 | 2 GB | 8 |
| s | 4 | 4 GB | 4 |
| m | 8 | 8 GB | 2 |
| l | 16 | 16 GB | 1 |

1 GB per vCPU, and every class fills the same 16 vCPU / 16 GB pool, which is what the C240's 48 GB leaves after ESXi, vCenter and the head node. Worker memory is fully reserved, so ESXi refuses to power on a worker that doesn't fit, and OpenTofu refuses a plan whose requests add up to more than the pool. `l` is bigger than one 14-core socket, so it gets 2 virtual sockets x 8 cores to match the host's NUMA layout.

## vSphere setup (one time)

1. Fill in `base/tofu/site.auto.tfvars`: datacenter, datastore, resource pool, parent folder, management port group, DNS, and the two template names. Create the parent folder (`hpc`). Port group names must be unique in the datacenter.
2. Make an AlmaLinux 9.8 template with `cloud-init` and `open-vm-tools` (`base_template`). OpenTofu passes cloud-init its settings through the VMware guestinfo datasource.
3. For `push-kit`: enable HTTP datastore access on vCenter, and create the `hpc-kit` folder on the datastore.
4. `tofu init` in each cluster directory and in `base/image`. Without registry access, put `vmware/vsphere` 2.15.x in a filesystem mirror.

## Usage

### 1. Build the offline repo (control VM)

Slurm is built from source RPMs with PMIx support (the EPEL package is outdated):

```bash
rpmbuild -ta slurm-<version>.tar.bz2 --with pmix
base/scripts/build-repo
```

### 2. Create the head node and send it the kit (control VM)

```bash
cd clusters/lab/cluster.1 && tofu apply      # folder + head node (no workers yet)
cd ../../..
base/scripts/push-kit clusters/lab/cluster.1 --repo   # config plus the offline repo
base/scripts/push-kit clusters/lab/cluster.1          # later: config only
```

### 3. Apply it (head node)

```bash
~/virtual-cluster/bin/head/pull-kit
ansible-playbook -c local -i localhost, ~/virtual-cluster/ansible/site.yml --ask-become-pass
```

`pull-kit` syncs the kit into `~/virtual-cluster` and, when the disc carries one, copies the offline repo to `/srv/nfs/apps/repo`. A second playbook run should report `changed=0`.

### 4. Golden image (once per site)

```bash
cd base/image && tofu apply      # builder on the chosen cluster's VLAN at its image_ip
# on that cluster's head node: ansible-playbook -i ansible/inventory/image.ini ansible/image.yml ansible/seal.yml
# in vCenter: take ONE snapshot of the powered-off builder; set worker_template in base/tofu/site.auto.tfvars
tofu state rm module.image       # keep the image VM when this root is reused
```

### 5. Workers

Add a request to the cluster's `requests.auto.tfvars.json` and apply; remove it and apply to tear it down. Other requests are untouched.

```json
{ "requests": { "0001": { "class": "xs", "count": 4 } } }
```

```bash
cd clusters/lab/cluster.1 && tofu apply
```

### Offline tests

```bash
cd clusters/lab/cluster.1 && tofu test -test-directory=../../../base/tofu/tests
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
- OpenTofu state (`*.tfstate`, one per cluster directory) is git-ignored. Back it up separately, or move it to a shared backend once several people run clusters.

## Status

Working on the Proxmox lab: head node, offline repo, Slurm controller and accounting, air-gap test passed.

Ported to vSphere and restructured for multiple clusters (not yet applied against vCenter). Next: bring up `clusters/lab/cluster.1` on the C240 (head node, golden image, worker smoke test), then the cluster create/destroy scripts, request deploy/teardown scripts, MPI benchmarks, monitoring.
