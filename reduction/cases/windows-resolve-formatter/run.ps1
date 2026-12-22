# rule-codes/toolchain-issues#90: resolves the package many times from local checkouts, as a Windows sweep does,
# with Windows Error Reporting's local dumps on, and names the stack of each crash in a notice. A run's log and
# artifacts need not be readable where the case is read, so every result is a notice. variant.sh calls it with the
# checked-out package. Environment: LIMIT, the seconds the resolves may take.
param([string]$Work, [string]$Case)
$ErrorActionPreference = 'Continue'
function Notice($title, $text) {
    $escaped = $text.Replace('%', '%25').Replace("`r", '').Replace("`n", '%0A')
    Write-Output "::notice title=$Case $title::$escaped"
}
$limit = 2400; if ($env:LIMIT) { $limit = [int]$env:LIMIT }
git config --global core.longpaths true

$dumps = 'C:\dumps'
New-Item -ItemType Directory -Force $dumps | Out-Null
$key = 'HKLM:\SOFTWARE\Microsoft\Windows\Windows Error Reporting\LocalDumps'
New-Item -Path $key -Force | Out-Null
Set-ItemProperty $key DumpFolder $dumps -Type ExpandString
Set-ItemProperty $key DumpType 2 -Type DWord
Set-ItemProperty $key DumpCount 10 -Type DWord

Set-Location $Work
$seen = @()
foreach ($try in 1..6) {
    swift package resolve --scratch-path C:/b0 *> C:\resolve0.log
    if ($LASTEXITCODE -eq 0) { break }
    $seen += $LASTEXITCODE
}
if (-not (Test-Path Package.resolved)) { Notice 'setup' "no first resolve; exit statuses $($seen -join ' ')"; exit 2 }

# Every dependency of this organization at its pinned commit, in a checkout of its own, and the root mirrored to it.
$mirrors = @()
foreach ($pin in (Get-Content -Raw Package.resolved | ConvertFrom-Json).pins) {
    $url = $pin.location -replace '\.git$', ''
    if ($url -notmatch 'github\.com/rule-') { continue }
    $name = ($url -split '/')[-1]
    git clone -q "$url" "C:/w/fleet/$name"
    git -C "C:/w/fleet/$name" checkout -q -B main $pin.state.revision
    $mirrors += @{ original = $url; mirror = "C:/w/fleet/$name" }
}
New-Item -ItemType Directory -Force .swiftpm\configuration | Out-Null
@{ object = $mirrors; version = 1 } | ConvertTo-Json -Depth 4 | Set-Content .swiftpm\configuration\mirrors.json
Remove-Item Package.resolved

$clock = [Diagnostics.Stopwatch]::StartNew()
$count = 0
$crashes = @()
while ($count -lt 60 -and $crashes.Count -lt 3 -and $clock.Elapsed.TotalSeconds -lt $limit) {
    Remove-Item -Recurse -Force C:\b, Package.resolved -ErrorAction SilentlyContinue
    swift package resolve --scratch-path C:/b *> C:\resolve.log
    $status = $LASTEXITCODE
    $count++
    if ($status -ne 0) {
        $last = Get-Content C:\resolve.log -Tail 1
        $crashes += "resolve $count status $status after: $last"
    }
}
Start-Sleep 20
$files = @(Get-ChildItem $dumps -Filter *.dmp -ErrorAction SilentlyContinue)
$swift = (swift --version | Select-Object -First 1)
Notice 'resolves' "$count resolves, $($crashes.Count) failed, $($files.Count) dumps, $($mirrors.Count) mirrored checkouts; $swift`n$($crashes -join "`n")"

$cdb = "${env:ProgramFiles(x86)}\Windows Kits\10\Debuggers\x64\cdb.exe"
if ($files.Count -eq 0) { exit 0 }
if (-not (Test-Path $cdb)) { Notice 'debugger' "no cdb.exe on this image; dumps: $($files.Name -join ' ')"; exit 0 }
$bin = Split-Path (Get-Command swift.exe).Source
$symbols = "srv*C:\sym*https://msdl.microsoft.com/download/symbols;$bin"
$i = 0
foreach ($file in ($files | Select-Object -First 3)) {
    $i++
    $out = & $cdb -z $file.FullName -y $symbols -c ".exr -1; .ecxr; r; u @rip L4; kn 60; q" 2>&1 | Out-String
    $out = $out | swift demangle | Out-String
    Write-Output "::group::cdb $($file.Name)"; Write-Output $out; Write-Output '::endgroup::'
    $lines = $out -split "`n" | ForEach-Object { $_.TrimEnd() }
    $record = $lines | Where-Object { $_ -match '^(ExceptionAddress|\s*ExceptionCode|Attempt to|\s*Parameter)' }
    $at = ($lines | Select-String -Pattern 'Child-SP' | Select-Object -First 1).LineNumber
    $stack = @()
    if ($at) { $stack = $lines[$at..([Math]::Min($at + 59, $lines.Count - 1))] | ForEach-Object { $_ -replace '^([0-9a-f]+) [0-9a-f`]+ [0-9a-f`]+ +', '$1 ' } | Where-Object { $_ -match '^[0-9a-f]+ ' } }
    $text = "$($file.Name)`n$($record -join "`n")`n$($stack -join "`n")"
    if ($text.Length -gt 4000) {
        Notice "stack $i" $text.Substring(0, 4000)
        Notice "stack $i rest" $text.Substring(4000, [Math]::Min(4000, $text.Length - 4000))
    } else { Notice "stack $i" $text }
}
