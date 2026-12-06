[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$AwsProfile,
    [Parameter(Mandatory)][string]$DatabricksProfile,
    [Parameter(Mandatory)][string]$DatabricksHost,
    [string]$VolumeRoot = '/Volumes/workspace/seatly/raw/orders',
    [ValidateRange(0, 1440)][int]$LagMinutes = 5,
    [string]$Manifest,
    [string]$Python = 'python'
)

$ErrorActionPreference = 'Stop'
$repo = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
$spool = Join-Path $repo 'data/out'

function Invoke-Checked {
    param([string]$Command, [string[]]$Arguments)
    & $Command @Arguments
    if ($LASTEXITCODE -ne 0) { throw "$Command exited with code $LASTEXITCODE." }
}

function Get-LocalExportPassword {
    if ($env:EXPORT_DB_PASSWORD) { return $env:EXPORT_DB_PASSWORD }
    $envFile = Join-Path $repo '.env'
    $values = @([IO.File]::ReadLines($envFile) | Where-Object { $_ -match '^EXPORT_DB_PASSWORD=[0-9a-fA-F]{64}$' })
    if ($values.Count -ne 1) {
        throw 'Set EXPORT_DB_PASSWORD in the shell or use one unquoted 64-character hex value in the root .env.'
    }
    return $values[0].Substring('EXPORT_DB_PASSWORD='.Length)
}

if ($Manifest) { $Manifest = (Resolve-Path -LiteralPath $Manifest).Path }
$null = [IO.Directory]::CreateDirectory($spool)
$lock = [IO.File]::Open((Join-Path $spool '.w1-smoke.lock'), 'OpenOrCreate', 'ReadWrite', 'None')
Push-Location $repo
try {
    if (!$Manifest) {
        $sourceSha = Invoke-Checked git @('rev-parse', 'HEAD')
        # Build separately with plain progress, then run with progress off: stdout of the run is captured
        # for the extractor's JSON, and Compose's interactive display fails on a redirected console.
        Invoke-Checked docker @('compose', '--progress', 'plain', '--profile', 'data', 'build', 'booking-export') | Out-Host
        $extract = Invoke-Checked docker @(
            'compose', '--progress', 'quiet', '--profile', 'data', 'run', '--rm', '-T', 'booking-export',
            'python', 'export.py', '--out-dir', '/out', '--source-git-commit', $sourceSha,
            '--lag-minutes', [string]$LagMinutes
        ) | Out-String | ConvertFrom-Json
        if ($extract.status -eq 'EMPTY') {
            Write-Output $extract.message
            return
        }
        if ($extract.status -ne 'EXTRACTED') { throw 'Extractor did not return a batch.' }
        $Manifest = Join-Path $spool $extract.manifest_name
    }

    $source = Get-Content -LiteralPath $Manifest -Raw -Encoding utf8 | ConvertFrom-Json
    $day = [string]$source.business_date
    $batch = [string]$source.batch_id
    if ($day -notmatch '^\d{4}-\d{2}-\d{2}$' -or $batch -notmatch '^[a-f0-9-]{36}$') {
        throw 'Invalid business date or batch ID in the manifest.'
    }
    $evidenceDirectory = Join-Path $spool 'evidence'
    $evidencePath = Join-Path $evidenceDirectory "$day-$batch.md"
    if (Test-Path -LiteralPath $evidencePath) {
        Write-Output "Evidence already exists at $evidencePath"
        return
    }
    $pendingPath = Join-Path $spool "$batch.pending-job.json"
    Write-Host "Batch $batch can be resumed with -Manifest '$Manifest'."

    $auth = Invoke-Checked databricks @(
        'auth', 'describe', '--profile', $DatabricksProfile, '--output', 'json'
    ) | Out-String | ConvertFrom-Json
    if ($auth.status -ne 'success') { throw "Databricks CLI authentication failed. $($auth.error | ConvertTo-Json -Compress)" }
    if (([string]$auth.details.host).TrimEnd('/') -ne $DatabricksHost.TrimEnd('/')) {
        throw 'The Databricks CLI profile must use the same workspace as the Files API.'
    }

    $oldPassword = $env:EXPORT_DB_PASSWORD
    try {
        $env:EXPORT_DB_PASSWORD = Get-LocalExportPassword
        $uploaded = Invoke-Checked $Python @(
            (Join-Path $PSScriptRoot 'upload.py'), $Manifest, '--aws-profile', $AwsProfile,
            '--databricks-host', $DatabricksHost, '--volume-root', $VolumeRoot
        ) | Out-String | ConvertFrom-Json
    } finally {
        $env:EXPORT_DB_PASSWORD = $oldPassword
    }
    $uploaded | ConvertTo-Json -Depth 10 | Set-Content -LiteralPath $pendingPath -Encoding utf8

    Push-Location (Join-Path $repo 'data/databricks')
    try {
        Invoke-Checked databricks @(
            'bundle', 'deploy', '--profile', $DatabricksProfile, '--var', "volume_root=$VolumeRoot"
        ) | Out-Host
        $output = Invoke-Checked databricks @(
            'bundle', 'run', 'seatly_w1_smoke', '--profile', $DatabricksProfile,
            '--var', "volume_root=$VolumeRoot", '--params', "business_date=$day,batch_id=$batch",
            '--output', 'json'
        ) | Out-String | ConvertFrom-Json
        $task = @($output.task_outputs | Where-Object TaskKey -eq 'verify_batch')
        if ($task.Count -ne 1 -or $task[0].Output.truncated) { throw 'Expected one complete notebook result.' }
        $notebook = $task[0].Output.result | ConvertFrom-Json
        $run = Invoke-Checked databricks @(
            'jobs', 'get-run', [string]$notebook.run_id, '--profile', $DatabricksProfile, '--output', 'json'
        ) | Out-String | ConvertFrom-Json
    } finally {
        Pop-Location
    }

    $result = $notebook.result
    if ($run.state.result_state -ne 'SUCCESS' -or !$run.run_page_url -or
        $result.status -ne 'SUCCESS' -or $result.business_date -ne $day -or $result.batch_id -ne $batch -or
        $result.rows -ne $source.row_count -or $result.confirmed_count -ne $source.confirmed_count -or
        $result.confirmed_amount_minor -ne $source.confirmed_amount_minor -or $result.sha256 -ne $source.sha256 -or
        $uploaded.s3.csv.sha256 -ne $source.sha256 -or $uploaded.volume.csv.sha256 -ne $source.sha256) {
        throw 'The workspace run, source controls and verified uploads do not agree.'
    }

    $dhaka = [TimeZoneInfo]::FindSystemTimeZoneById('Bangladesh Standard Time')
    $runTime = [TimeZoneInfo]::ConvertTime([DateTimeOffset]::FromUnixTimeMilliseconds($run.start_time), $dhaka)
    $null = [IO.Directory]::CreateDirectory($evidenceDirectory)
    $fence = [string][char]96 * 3
    $evidence = @(
        '# D3-02 Week 1 data-path smoke test'
        ''
        "- Run date and time $($runTime.ToString('yyyy-MM-dd HH:mm:ss')) Asia/Dhaka"
        "- Source commit $($source.source_git_commit)"
        "- Source controls $($source.row_count) rows, $($source.confirmed_count) confirmed, $($source.confirmed_amount_minor) confirmed minor units"
        "- S3 CSV s3://$($uploaded.bucket)/$($uploaded.s3.csv.key), version $($uploaded.s3.csv.version_id), SHA-256 $($uploaded.s3.csv.sha256)"
        "- S3 manifest s3://$($uploaded.bucket)/$($uploaded.s3.manifest.key), version $($uploaded.s3.manifest.version_id), SHA-256 $($uploaded.s3.manifest.sha256)"
        "- Volume CSV $($uploaded.volume.csv.path), SHA-256 $($uploaded.volume.csv.sha256)"
        "- Volume manifest $($uploaded.volume.manifest.path), SHA-256 $($uploaded.volume.manifest.sha256)"
        "- Job seatly_w1_smoke run $($run.run_id) $($run.run_page_url)"
        ''
        '| Stage | Rows |'
        '| --- | ---: |'
        "| Source snapshot and CSV | $($source.row_count) |"
        "| S3 CSV verified by checksum | $($source.row_count) |"
        "| Volume CSV verified by download checksum | $($source.row_count) |"
        "| Databricks notebook | $($result.rows) |"
        ''
        '## Manifest'
        ''
        "${fence}json"
        ($source | ConvertTo-Json -Depth 10)
        $fence
        ''
        '## Job result'
        ''
        "${fence}json"
        ($result | ConvertTo-Json -Depth 10)
        $fence
    )
    $temporaryEvidence = "$evidencePath.tmp"
    $evidence | Set-Content -LiteralPath $temporaryEvidence -Encoding utf8
    Move-Item -LiteralPath $temporaryEvidence -Destination $evidencePath
    Remove-Item -LiteralPath $pendingPath
    Write-Output "Evidence written to $evidencePath"
} finally {
    Pop-Location
    $lock.Dispose()
}
