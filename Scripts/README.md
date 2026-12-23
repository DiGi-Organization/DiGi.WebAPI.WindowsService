# Scripts of DiGi.WebAPI.WindowsService — Index

Scripts that concern only the Windows service that hosts the Web API. The scripts that serve every repository, and the conventions for both, are in
`DiGi.Maintenance/Scripts` (paths are relative to the workspace root; `Maintenance - Scripts.md` in
`DiGi.Maintenance/documentation/AI Guidelines`). Run them from this folder unless a section says otherwise.

| Script | Run when |
|--------|----------|
| [UpdateWebAPIService.ps1](UpdateWebAPIService.ps1) | Installing a deployed service **on the server**, as administrator - only by the owner or on the owner's request, `-Preview` first. |

Keys and machine settings stay in `DiGi.Maintenance/user files`: never put one here or in this file, both are public.

## Update the Web API service on a server
`UpdateWebAPIService.ps1` runs **on the server**, as administrator, in Windows PowerShell 5.1 or PowerShell 7, from the `Scripts` folder of the synchronized software directory. It refuses a folder that does not match its list (synchronization not finished), stops the service, copies new and changed files, removes old program files, starts the service and checks that it answers. `Node.json`, `NodeAdmin.json`, logs, data and folders that exist only on the server stay; every other settings file in the deployed folder (`*.conf`, `appsettings.json`) replaces the one of the server and is named in the output.
```powershell
# See what would change
powershell -NoProfile -ExecutionPolicy Bypass -File ".\UpdateWebAPIService.ps1" -Preview

# Update
powershell -NoProfile -ExecutionPolicy Bypass -File ".\UpdateWebAPIService.ps1"
```

`DiGi.Maintenance/Scripts/Deploy.ps1` copies the script from here into `Scripts` of the software directory. Started from this
folder without `-Source` it finds no deployed service and refuses.
