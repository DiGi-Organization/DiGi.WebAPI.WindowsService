<#
.SYNOPSIS
    Copies the Web API service with its extensions into the software directory, ready for the update on the server.

.DESCRIPTION
    Runs on the build computer. Every deploy that carries the service calls it (DiGi.Maintenance's and bodyplan's Deploy.ps1),
    after they copied their extensions into bin\extensions. Nothing else may write this folder of the software directory.

    1. Copies bin to <SoftwareDirectory>\DiGi.WebAPI.WindowsService, without the settings of DiGi Node,
       'extensions\node\Node.json' and 'NodeAdmin.json': they belong to the server (DiGi.Node D98), and NodeAdmin.json holds
       the operator key. The committed files go along as 'Node.default.json' and 'NodeAdmin.default.json'.
    2. Copies UpdateWebAPIService.ps1, which installs the service on the server, to
       <SoftwareDirectory>\Scripts\ALIWAVA, the folder of the database server.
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

$baseDir = (Resolve-Path "$PSScriptRoot\..\..").Path
$source = "$baseDir\$name_Service\bin"
$path_Sync = "$baseDir\DiGi.Maintenance\Scripts\SyncDirectory.ps1"
$path_WriteFileList = "$baseDir\DiGi.Maintenance\Scripts\WriteFileList.ps1"

if ([string]::IsNullOrWhiteSpace($SoftwareDirectory)) {
    Write-Host "-SoftwareDirectory is not set." -ForegroundColor Red
    exit 2
}

if (-not (Test-Path -LiteralPath "$source\$name_Service.exe")) {
    Write-Host "There is no built service in $source." -ForegroundColor Red
    exit 2
}

foreach ($path in @($path_Sync, $path_WriteFileList)) {
    if (-not (Test-Path -LiteralPath $path)) {
        Write-Host "'$path' not found. Pull DiGi.Maintenance." -ForegroundColor Red
        exit 2
    }
}

try {
    New-Item -ItemType Directory -Path "$SoftwareDirectory\Scripts\ALIWAVA", "$SoftwareDirectory\$name_Service" -Force | Out-Null
    $destination = (Resolve-Path -LiteralPath "$SoftwareDirectory\$name_Service").ProviderPath.TrimEnd("\")

    # The old list first: from here on the server refuses the folder until the new one is there.
    Remove-Item -LiteralPath "$destination.sha256" -Force -ErrorAction SilentlyContinue

    foreach ($name in $Extensions.Keys) {
        if (-not (Test-Path -LiteralPath $Extensions[$name])) {
            throw "There is no $($Extensions[$name]), the source of the extension '$name'."
        }

        & $path_WriteFileList -Source $Extensions[$name] -Destination "$source\extensions\$name" -CheckOnly
        if ($LASTEXITCODE -ne 0) {
            throw "The extension '$name' is not whole in $source."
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

    Copy-Item -LiteralPath "$PSScriptRoot\UpdateWebAPIService.ps1" -Destination "$SoftwareDirectory\Scripts\ALIWAVA" -Force
}
catch {
    Write-Host "The service is not deployed whole: $($_.Exception.Message)" -ForegroundColor Red
    Write-Host "The server cannot be updated from it. Once the cause is gone, deploy again (-SkipBuild is enough)." -ForegroundColor Red
    exit 1
}

& $path_WriteFileList -Source $source -Destination $destination -ExcludePath $paths_Settings
exit $LASTEXITCODE
