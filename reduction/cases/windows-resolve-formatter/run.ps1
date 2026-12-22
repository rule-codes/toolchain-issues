# rule-codes/toolchain-issues#90: resolves the package many times from local checkouts, as a Windows sweep does,
# with SwiftPM under cdb, and names the stack of each crash in a notice. A run's log and
# artifacts need not be readable where the case is read, so every result is a notice. variant.sh calls it with the
# checked-out package. -PageHeap turns Windows' full page heap on for swift-package.exe, so that a write past a
# block stops where it happens. Environment: LIMIT, the seconds the resolves may take.
param([string]$Work, [string]$Case, [switch]$PageHeap)
$ErrorActionPreference = 'Continue'
function Notice($title, $text) {
    $escaped = $text.Replace('%', '%25').Replace("`r", '').Replace("`n", '%0A')
    Write-Output "::notice title=$Case $title::$escaped"
}
$limit = 2400; if ($env:LIMIT) { $limit = [int]$env:LIMIT }
git config --global core.longpaths true

$debuggers = "${env:ProgramFiles(x86)}\Windows Kits\10\Debuggers\x64"
$cdb = "$debuggers\cdb.exe"
if (-not (Test-Path $cdb)) { Notice 'debugger' 'no cdb.exe on this image'; exit 2 }
$bin = Split-Path (Get-Command swift.exe).Source
$symbols = "srv*C:\sym*https://msdl.microsoft.com/download/symbols;$bin"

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

if ($PageHeap) { & "$debuggers\gflags.exe" /p /enable swift-package.exe /full | Out-Null }
# The debugger runs its commands only when SwiftPM stops on an exception; -hd keeps the ordinary heap.
$commands = '.echo CRASH; .lastevent; .exr -1; r; u @rip L4; kn 60; q'
$clock = [Diagnostics.Stopwatch]::StartNew()
$count = 0
$crashes = 0
$failures = @()
while ($count -lt 200 -and $crashes -lt 2 -and $clock.Elapsed.TotalSeconds -lt $limit) {
    Remove-Item -Recurse -Force C:\b, Package.resolved -ErrorAction SilentlyContinue
    $null | & $cdb -g -G -hd -y $symbols -c $commands "$bin\swift-package.exe" resolve --scratch-path C:/b *> C:\resolve.log
    $status = $LASTEXITCODE
    $count++
    $lines = @(Get-Content C:\resolve.log)
    $hit = $lines | Select-String -Pattern '^CRASH$' | Select-Object -First 1
    if (-not $hit) {
        if ($status -ne 0) { $failures += "resolve $count status $status after: $($lines[-1])" }
        continue
    }
    $crashes++
    $start = [Math]::Max(0, $hit.LineNumber - 1)
    $out = $lines[$start..($lines.Count - 1)] | swift demangle | Out-String
    Write-Output "::group::cdb resolve $count"; Write-Output $out; Write-Output '::endgroup::'
    $all = $out -split "`n" | ForEach-Object { $_.TrimEnd() }
    $record = $all | Where-Object { $_ -match '^(Last event|ExceptionAddress|\s*ExceptionCode|Attempt to|\s*Parameter)' }
    $at = ($all | Select-String -Pattern 'Child-SP' | Select-Object -First 1).LineNumber
    $stack = @()
    if ($at) { $stack = $all[$at..([Math]::Min($at + 59, $all.Count - 1))] | ForEach-Object { $_ -replace '^([0-9a-f]+) [0-9a-f`]+ [0-9a-f`]+ +', '$1 ' } | Where-Object { $_ -match '^[0-9a-f]+ ' } }
    $before = $lines[[Math]::Max(0, $start - 3)..[Math]::Max(0, $start - 1)]
    $text = "resolve $count, after:`n$($before -join "`n")`n$($record -join "`n")`n$($stack -join "`n")"
    if ($text.Length -gt 4000) {
        Notice "stack $crashes" $text.Substring(0, 4000)
        Notice "stack $crashes rest" $text.Substring(4000, [Math]::Min(4000, $text.Length - 4000))
    } else { Notice "stack $crashes" $text }
}
$swift = (swift --version | Select-Object -First 1)
Notice 'resolves' "$count resolves under cdb, $crashes stopped on an exception, $($failures.Count) other failures, $($mirrors.Count) mirrored checkouts; $swift`n$($failures -join "`n")"
