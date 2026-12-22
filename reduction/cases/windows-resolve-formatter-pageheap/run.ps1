# windows-resolve-formatter with the full page heap on.
param([string]$Work, [string]$Case)
& "$PSScriptRoot\..\windows-resolve-formatter\run.ps1" -Work $Work -Case $Case -PageHeap
