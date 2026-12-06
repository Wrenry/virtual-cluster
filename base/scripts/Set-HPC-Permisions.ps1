Import-Module VCF.PowerCLI
Set-PowerCLIConfiguration -InvalidCertificateAction Ignore -Scope User -Confirm:$false

function Connect-vsphere {
    Connect-VIServer -Server 172.16.202.100
}


$need = @(
 'VirtualMachine.Provisioning.Clone','VirtualMachine.Provisioning.DeployTemplate',
 'VirtualMachine.Inventory.CreateFromExisting','VirtualMachine.Inventory.Create','VirtualMachine.Inventory.Delete',
 'VirtualMachine.Config.AddNewDisk','VirtualMachine.Config.AddRemoveDevice','VirtualMachine.Config.EditDevice',
 'VirtualMachine.Config.AdvancedConfig','VirtualMachine.Config.CPUCount','VirtualMachine.Config.Memory',
 'VirtualMachine.Config.Resource','VirtualMachine.Config.Settings','VirtualMachine.Config.Annotation',
 'VirtualMachine.Config.DiskExtend',
 'VirtualMachine.Config.Rename',
 'VirtualMachine.Config.SwapPlacement'
 'VirtualMachine.Interact.PowerOn','VirtualMachine.Interact.PowerOff',
 'VirtualMachine.Interact.DeviceConnection','VirtualMachine.Interact.SetCDMedia',
 'Resource.AssignVMToPool','Resource.CreatePool','Resource.EditPool','Resource.DeletePool',
 'Datastore.AllocateSpace','Datastore.Browse','Datastore.FileManagement',
 'Network.Assign','Folder.Create','Folder.Delete'
)

$role = Get-VIRole -Name '_WREN Virtual Cluster Admin'    # or _WCN
Set-VIRole -Role $role -AddPrivilege (Get-VIPrivilege -Id $need)


$principal = 'VSPHERE.LOCAL\Virtual Cluster Admin'   # exactly as the Permissions tab shows it
$role      = Get-VIRole -Name '_WREN Virtual Cluster Admin'
$dc        = Get-Datacenter -Name 'wren-craft.net'


$targets = @(
  Get-Cluster   -Name 'Virtual Cluster Hosts'
  Get-Datastore -Name 'Templates'
  Get-Folder -Name Templates -Location $dc -Type VM |
    Get-Folder -Name HPC -NoRecursion
  Get-Folder -Name TEAM-* -Location $dc -Type VM |
    Get-Folder -Name HPC -NoRecursion
)
foreach ($t in 'TEAM-A','TEAM-B','TEAM-C') {
  $targets += Get-Datastore -Name "HPC-$t"
  $targets += Get-VDPortgroup -Name "$t-SERVERS","$t-WORKERS"
}

foreach ($e in $targets) {
  $have = Get-VIPermission -Entity $e -Principal $principal -ErrorAction SilentlyContinue |
          Where-Object Role -eq $role.Name
  if (-not $have) {
    New-VIPermission -Entity $e -Principal $principal -Role $role -Propagate:$true | Out-Null
    "granted  $($e.Name)"
  } else { "exists   $($e.Name)" }
}