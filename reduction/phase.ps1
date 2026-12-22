# Runs a compiler command line again, with -frontend -c replaced by -frontend -<Phase>, and says whether it ended
# within Limit seconds. What the compiler wrote to standard error, up to the moment it was stopped, goes to the file
# Output. variant.sh calls it for a compiler that stalled.
param([string]$File, [string]$Phase, [int]$Limit, [string]$Directory, [string]$Output)
$line = (Get-Content -Raw $File).Trim()
if ($line.StartsWith('"')) {
    $end = $line.IndexOf('"', 1); $exe = $line.Substring(1, $end - 1); $rest = $line.Substring($end + 1)
} else {
    $end = $line.IndexOf(' '); $exe = $line.Substring(0, $end); $rest = $line.Substring($end + 1)
}
$rest = (' ' + $rest.TrimStart()).Replace(' -frontend -c ', " -frontend -$Phase ")
if (-not $rest.Contains(" -frontend -$Phase ")) { "no -frontend -c in the command line"; exit }
$info = New-Object System.Diagnostics.ProcessStartInfo $exe, $rest
$info.UseShellExecute = $false
$info.RedirectStandardError = $true
$info.RedirectStandardOutput = $true
$info.WorkingDirectory = $Directory
$process = [System.Diagnostics.Process]::Start($info)
$errors = $process.StandardError.ReadToEndAsync()
$null = $process.StandardOutput.ReadToEndAsync()
$start = Get-Date
if (-not $process.WaitForExit($Limit * 1000)) {
    $cpu = [int]$process.TotalProcessorTime.TotalSeconds
    $memory = [int]($process.WorkingSet64 / 1048576)
    $process.Kill()
    $process.WaitForExit()
    "hang after $Limit s, cpu $cpu s, memory $memory MB"
} else {
    $seconds = [int]((Get-Date) - $start).TotalSeconds
    $first = ($errors.Result -split "`n" | Where-Object { $_ -match 'error|assert|Stack|crash' } | Select-Object -First 1)
    $all = ($errors.Result -split "`n" | Where-Object { $_ -match 'error|warning|note' } | Select-Object -First 4) -join ' | '
    "exit $($process.ExitCode) after $seconds s: $all"
}
if ($Output) { [System.IO.File]::WriteAllText($Output, $errors.Result) }
