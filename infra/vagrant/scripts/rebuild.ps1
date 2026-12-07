[CmdletBinding()]
param([string]$LogPath)

$ErrorActionPreference = 'Stop'
$vmDir = Split-Path -Parent $PSScriptRoot
$repo = (Resolve-Path (Join-Path $vmDir '..\..')).Path
if (!$LogPath) {
    $stamp = Get-Date -Format yyyyMMdd-HHmm
    $LogPath = Join-Path (Split-Path -Parent $repo) "evidence\660598\rebuild-$stamp.log"
}
$LogPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($LogPath)
[IO.Directory]::CreateDirectory((Split-Path -Parent $LogPath)) | Out-Null
# Preserve earlier evidence if the same path is used twice.
$utf8 = [Text.UTF8Encoding]::new($false)
function Write-Evidence([string]$Line) {
    [IO.File]::AppendAllText($LogPath, $Line + [Environment]::NewLine, $utf8)
    Write-Host $Line
}
function Invoke-Logged([string]$Program, [string[]]$Arguments) {
    # Windows PowerShell wraps redirected native stderr in ErrorRecord.
    $ErrorActionPreference = 'Continue'
    & $Program @Arguments 2>&1 | ForEach-Object {
        Write-Evidence ([string]$_)
        if ($Program -eq 'vagrant' -and $Arguments[0] -eq 'up' -and
            [string]$_ -match 'Seatly node Ready\s*$') {
            Write-Evidence ("Ready observed {0:F1}s after vagrant up started" -f $up.Elapsed.TotalSeconds)
        }
    }
    if ($LASTEXITCODE -ne 0) { throw "$Program $($Arguments[0]) failed ($LASTEXITCODE)" }
}

Push-Location $vmDir
$destroy = [Diagnostics.Stopwatch]::new()
$up = [Diagnostics.Stopwatch]::new()
$ready = 'no'
$revision = 'unknown'
try {
    $revision = git rev-parse HEAD
    if ($LASTEXITCODE -ne 0) { throw 'Cannot read Git revision' }
    Write-Evidence ("{0:u} HEAD={1}" -f [DateTime]::UtcNow, $revision)
    Invoke-Logged git @('status', '--short', '--untracked-files=all')
    # Fingerprint the actual inputs when the review build precedes the commit.
    $inputs = @(Get-Item Vagrantfile) + @(Get-ChildItem provision,scripts -File)
    foreach ($file in $inputs) {
        $hash = (Get-FileHash -LiteralPath $file.FullName -Algorithm SHA256).Hash
        Write-Evidence "SHA256 $hash $($file.Name)"
    }
    $destroy.Start()
    try { Invoke-Logged vagrant @('destroy', '-f') } finally { $destroy.Stop() }
    $up.Start()
    try { Invoke-Logged vagrant @('up', '--provider=virtualbox') } finally { $up.Stop() }
    Invoke-Logged kubectl @('--kubeconfig', '.kube/seatly-dev.yaml', 'wait',
        '--for=condition=Ready', 'nodes', '--all', '--timeout=60s')
    $ready = 'yes'
    Invoke-Logged vagrant @('ssh', '-c', 'bash /seatly/infra/vagrant/scripts/measure-dr1.sh')
} catch {
    Write-Evidence $_.Exception.Message
    throw
} finally {
    Pop-Location
    Write-Evidence ("commit={0} destroy={1:F1}s up={2:F1}s nodeReady={3}" -f
        $revision, $destroy.Elapsed.TotalSeconds, $up.Elapsed.TotalSeconds, $ready)
}
