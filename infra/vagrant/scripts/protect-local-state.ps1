param([Parameter(Mandatory)][string]$MachineDirectory)

$ErrorActionPreference = 'Stop'
$user = [Security.Principal.WindowsIdentity]::GetCurrent().User
$rule = [Security.AccessControl.FileSystemAccessRule]::new(
    $user, 'FullControl', 'ContainerInherit,ObjectInherit', 'None', 'Allow')
$kubeDirectory = Join-Path (Split-Path -Parent $PSScriptRoot) '.kube'
$monitoringDirectory = Join-Path (Split-Path -Parent $PSScriptRoot) '.monitoring'
foreach ($path in @($MachineDirectory, $kubeDirectory, $monitoringDirectory)) {
    $dir = [IO.Directory]::CreateDirectory($path)
    $acl = $dir.GetAccessControl()
    $acl.SetAccessRuleProtection($true, $false)
    foreach ($oldRule in @($acl.Access)) { $acl.RemoveAccessRuleSpecific($oldRule) }
    $acl.AddAccessRule($rule)
    $dir.SetAccessControl($acl)
}
