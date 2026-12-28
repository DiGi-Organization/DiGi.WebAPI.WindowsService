<#
.SYNOPSIS
    Copies the Web API service with its extensions into the software directory, ready for the update on the server.

.DESCRIPTION
    Runs on the build computer. Every deploy that carries the service calls it (DiGi.Maintenance's and bodyplan's Deploy.ps1),
    after they copied their extensions into bin\extensions. Nothing else may write this folder of the software directory.

    1. Copies bin to <SoftwareDirectory>\DiGi.WebAPI.WindowsService, without the settings of DiGi Node,
       'extensions\node\Node.json' and 'NodeAdmin.json': they belong to the server (DiGi.Node D98), and NodeAdmin.json holds
       the operator key. The committed files go along as 'Node.default.json' and 'NodeAdmin.default.json'.
    2. Copies UpdateWebAPIService.ps1, which installs the service on the server, to <SoftwareDirectory>\Scripts.
    3. Lists the files with their SHA-256 in 'DiGi.WebAPI.WindowsService.sha256' beside the folder. That script installs
       nothing that differs from the list, so a folder that is still being synchronized is never installed.

    A copy that is not whole gets no list, and the server then refuses the update.

    Exit codes: 0 copied and listed, 1 not copied whole or not listed, 2 invalid invocation.

.PARAMETER SoftwareDirectory
    The software directory, SOFTWARE_DIRECTORY of the caller's Directories.conf.

.PARAMETER Extensions
    The extensions the caller has just copied into bin\extensions: name = source folder. Each is checked to be there whole.

.PARAMETER RemoveLogs
    If true (default), the 'logs' folder and the *.log files of bin are not copied.

.EXAMPLE
    & ".\DeployWebAPIService.ps1" -SoftwareDirectory "<Folder>" -Extensions @{ node = "..\..\DiGi.Node\bin" }
#>
param (
    [string]$SoftwareDirectory = "",
    [hashtable]$Extensions = @{},
    [bool]$RemoveLogs = $true
)

$ErrorActionPreference = "Stop"

$name_Service = "DiGi.WebAPI.WindowsService"
$names_NodeSettings = @("Node", "NodeAdmin")

# The synchronization client locks each file it uploads, i.e. the ones just copied: they are waited for, all together
# no longer than this.
$listTimeoutSeconds = 120

$baseDir = (Resolve-Path "$PSScriptRoot\..\..").Path
$source = "$baseDir\$name_Service\bin"
$path_Sync = "$baseDir\DiGi.Maintenance\Scripts\SyncDirectory.ps1"

# The files of a source that did not reach the destination whole. Logs and reports are no part of a deploy.
function Get-MissingFiles {
    param([string]$Source, [string]$Destination, [string[]]$ExcludePath)

    $directory = (Resolve-Path -LiteralPath $Source).ProviderPath.TrimEnd("\")
    foreach ($file in Get-ChildItem -LiteralPath $directory -Recurse -File -Force) {
        $relativePath = $file.FullName.Substring($directory.Length + 1)
        if ($ExcludePath -contains $relativePath -or $relativePath -match '(\A|\\)logs\\|\Areports\\' -or $relativePath -like "*.log") {
            continue
        }

        $file_Destination = Get-Item -LiteralPath (Join-Path $Destination $relativePath) -Force -ErrorAction SilentlyContinue
        if ($null -eq $file_Destination -or $file_Destination.Length -ne $file.Length) {
            $relativePath
        }
    }
}

# The SHA-256 of a file, waiting while another process locks it. Throws after the deadline.
function Get-UnlockedFileHash {
    param([string]$Path, [datetime]$Deadline)

    while ($true) {
        try {
            return (Get-FileHash -LiteralPath $Path -Algorithm SHA256 -ErrorAction Stop).Hash
        }
        catch {
            if ((Get-Date) -ge $Deadline) {
                throw
            }

            Start-Sleep -Milliseconds 500
        }
    }
}

if ([string]::IsNullOrWhiteSpace($SoftwareDirectory)) {
    Write-Host "-SoftwareDirectory is not set." -ForegroundColor Red
    exit 2
}

if (-not (Test-Path -LiteralPath "$source\$name_Service.exe")) {
    Write-Host "There is no built service in $source." -ForegroundColor Red
    exit 2
}

if (-not (Test-Path -LiteralPath $path_Sync)) {
    Write-Host "'$path_Sync' not found. Pull DiGi.Maintenance." -ForegroundColor Red
    exit 2
}

try {
    New-Item -ItemType Directory -Path "$SoftwareDirectory\Scripts", "$SoftwareDirectory\$name_Service" -Force | Out-Null
    $destination = (Resolve-Path -LiteralPath "$SoftwareDirectory\$name_Service").ProviderPath.TrimEnd("\")
    $path_List = "$destination.sha256"

    # The old list first: from here on the server refuses the folder until the new one is there.
    Remove-Item -LiteralPath $path_List -Force -ErrorAction SilentlyContinue

    foreach ($name in $Extensions.Keys) {
        if (-not (Test-Path -LiteralPath $Extensions[$name])) {
            throw "There is no $($Extensions[$name]), the source of the extension '$name'."
        }

        $missing = @(Get-MissingFiles -Source $Extensions[$name] -Destination "$source\extensions\$name")
        if ($missing.Count -gt 0) {
            throw "The extension '$name' is not whole in $source. $($missing.Count) file(s) are missing or differ, for example $($missing[0])."
        }
    }

    # --- Copy ---
    Write-Host "Processing: $source -> $destination" -ForegroundColor White
    $paths_Settings = @($names_NodeSettings | ForEach-Object { "extensions\node\$_.json" })
    $excludeDirectory = @("reports")
    $excludeFile = @()
    if ($RemoveLogs) {
        $excludeDirectory += "logs"
        $excludeFile += "*.log"
    }

    & $path_Sync -Source $source -Destination $destination -ExcludeDirectory $excludeDirectory -ExcludeFile $excludeFile -ExcludePath $paths_Settings

    # A folder that could not be cleaned may still hold them.
    foreach ($relativePath in $paths_Settings) {
        if (Test-Path -LiteralPath "$destination\$relativePath") {
            Remove-Item -LiteralPath "$destination\$relativePath" -Force
        }
    }

    # The committed settings as a template for a server that has none yet, never the ones of 'user files'.
    if (Test-Path -LiteralPath "$source\extensions\node") {
        foreach ($name in $names_NodeSettings) {
            Copy-Item -LiteralPath "$baseDir\DiGi.Node\files\$name.json" -Destination "$destination\extensions\node\$name.default.json" -Force
        }
    }

    Copy-Item -LiteralPath "$PSScriptRoot\UpdateWebAPIService.ps1" -Destination "$SoftwareDirectory\Scripts" -Force

    $missing = @(Get-MissingFiles -Source $source -Destination $destination -ExcludePath $paths_Settings)
    if ($missing.Count -gt 0) {
        throw "$($missing.Count) file(s) did not reach $destination whole, for example $($missing[0])."
    }

    # --- List ---
    # Never a line without a hash: the server script refuses such a list.
    $deadline = (Get-Date).AddSeconds($listTimeoutSeconds)
    $lines = @(Get-ChildItem -LiteralPath $destination -Recurse -File -Force | Sort-Object FullName | ForEach-Object {
        "$(Get-UnlockedFileHash -Path $_.FullName -Deadline $deadline) $($_.FullName.Substring($destination.Length + 1))"
    })
    [System.IO.File]::WriteAllLines($path_List, [string[]]$lines)
}
catch {
    Write-Host "The service is not deployed whole: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "The server cannot be updated from it. Once the cause is gone, deploy again (-SkipBuild is enough)." -ForegroundColor Red
    exit 1
}

Write-Host "Listed $($lines.Count) files in $path_List." -ForegroundColor Green
exit 0
