# Exports the GankPlates log to a plain text file on your Desktop.
# Run Export-Log.bat (double-click). /reload in game first so the log is saved.
# Works from AddOns\GankPlates\tools: finds the WoW folder from its own location.

$root = Resolve-Path (Join-Path $PSScriptRoot '..\..\..\..')
$pattern = Join-Path $root 'WTF\Account\*\SavedVariables\GankPlates.lua'
$files = Get-ChildItem -Path $pattern -ErrorAction SilentlyContinue | Sort-Object LastWriteTime -Descending

if (-not $files) {
    Write-Host "Couldn't find GankPlates.lua under $root\WTF\Account."
    Write-Host "Check this script is in Interface\AddOns\GankPlates\tools, and /reload in game first."
    exit 1
}

$sv = $files[0]
$out = Join-Path ([Environment]::GetFolderPath('Desktop')) 'GankPlates-log.txt'

$logLines = New-Object System.Collections.Generic.List[string]
$counts = New-Object System.Collections.Generic.List[string]
$section = ''

foreach ($line in Get-Content -LiteralPath $sv.FullName) {
    if ($line -match '^\s*\["lines"\]') { $section = 'lines'; continue }
    if ($line -match '^\s*\["stats"\]') { $section = 'stats'; continue }
    if ($line -match '^\s*\["[A-Za-z]+"\]\s*=\s*\{\s*$') { $section = ''; continue }

    if ($section -eq 'lines' -and $line -match '^\s*"(.*)",\s*(--.*)?$') {
        $logLines.Add(($matches[1] -replace '\\"', '"' -replace '\\\\', '\'))
    }
    elseif ($section -eq 'stats' -and $line -match '^\s*\["(.*)"\]\s*=\s*(\d+),') {
        $counts.Add("$($matches[1]) = $($matches[2])")
    }
}

$result = New-Object System.Collections.Generic.List[string]
$result.Add("GankPlates log exported $(Get-Date -Format 'yyyy-MM-dd HH:mm')")
$result.Add("From: $($sv.FullName) (saved $($sv.LastWriteTime))")
$result.Add('')
$result.Add('== Errors ==')
$errors = $logLines | Where-Object { $_ -match '\[ERROR\]' }
if ($errors) { $errors | ForEach-Object { $result.Add($_) } } else { $result.Add('(none)') }
$result.Add('')
$result.Add('== Counts ==')
$counts | Sort-Object | ForEach-Object { $result.Add($_) }
$result.Add('')
$result.Add('== Log ==')
$logLines | ForEach-Object { $result.Add($_) }

Set-Content -LiteralPath $out -Value $result -Encoding UTF8
Write-Host "Saved: $out"
