# Scripts of DiGi.WebAPI.WindowsService — Index

Scripts that concern only the Windows service that hosts the Web API. The scripts that serve every repository, and the conventions for both, are in
`DiGi.Maintenance/Scripts` (paths are relative to the workspace root; `Maintenance - Scripts.md` in
`DiGi.Maintenance/documentation/AI Guidelines`). Run them from this folder unless a section says otherwise.

| Script | Run when |
|--------|----------|
| [DeployWebAPIService.ps1](DeployWebAPIService.ps1) | Copying the service into the software directory **on the build computer**. `DiGi.Maintenance/Scripts/Deploy.ps1` and bodyplan's `Scripts/Deploy.ps1` call it; seldom run by hand. |
| [UpdateWebAPIService.ps1](UpdateWebAPIService.ps1) | Installing a deployed service **on the server**, as administrator - only by the owner or on the owner's request, `-Preview` first. |

Keys and machine settings stay in `DiGi.Maintenance/user files`: never put one here or in this file, both are public.

## Copy the service into the software directory
`DeployWebAPIService.ps1` copies `bin` with every extension in it to `<SoftwareDirectory>\DiGi.WebAPI.WindowsService`. `extensions\node\Node.json` and `NodeAdmin.json` never go along: they belong to the server, and the second holds the operator key. The server gets the committed files as `*.default.json`, `UpdateWebAPIService.ps1` in `Scripts\ALIWAVA`, and `DiGi.WebAPI.WindowsService.sha256`, the list of the files. Files that Nextcloud still locks are waited for, up to two minutes together. When something did not arrive whole there is no list, and the exit code is 1. **Copy the service there in no other way**, or the key gets out and the server refuses the folder.
```powershell
pwsh -NoProfile -ExecutionPolicy Bypass -File ".\DeployWebAPIService.ps1" -SoftwareDirectory "<Folder>"
```

## Update the Web API service on a server
`UpdateWebAPIService.ps1` runs **on the server**, as administrator, in Windows PowerShell 5.1 or PowerShell 7, from the `Scripts\ALIWAVA` folder of the synchronized software directory. It refuses a folder that does not match its list (synchronization not finished) and a list with a line that has no hash, stops the service, copies new and changed files, removes old program files, starts the service and checks that it answers. `Node.json`, `NodeAdmin.json`, logs, data and folders that exist only on the server stay; every other settings file in the deployed folder (`*.conf`, `appsettings.json`) replaces the one of the server and is named in the output.
```powershell
# See what would change
powershell -NoProfile -ExecutionPolicy Bypass -File ".\UpdateWebAPIService.ps1" -Preview

# Update
powershell -NoProfile -ExecutionPolicy Bypass -File ".\UpdateWebAPIService.ps1"
```

`DeployWebAPIService.ps1` copies the script from here into `Scripts` of the software directory. Started from this
folder without `-Source` it finds no deployed service and refuses.
