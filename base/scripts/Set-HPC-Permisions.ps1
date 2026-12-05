Import-Module VCF.PowerCLI
Set-PowerCLIConfiguration -InvalidCertificateAction Ignore -Scope User -Confirm:$false

function Connect-vsphere {
    Connect-VIServer -Server 172.16.202.100
}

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
  $targets += Get-Folder -Location $hpc -Name HeadNode,Clusters -NoRecursion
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