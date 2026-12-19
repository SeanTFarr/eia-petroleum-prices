# refresh_prices.ps1
# Purpose : Run both loaders (spot and retail prices) and keep a log. Windows Task
#           Scheduler runs this weekly, when nobody is watching the screen, so the
#           log is how you see what happened.
# Run it  : .\python\refresh_prices.ps1

# $PSScriptRoot is the folder this script is in (python\), so its parent is the project folder.
$project = Split-Path $PSScriptRoot -Parent
$python  = Join-Path $project '.venv\Scripts\python.exe'
$log     = Join-Path $project 'logs\refresh.log'

# Create logs\ the first time. -Force means "no error if it already exists".
New-Item -ItemType Directory -Force (Split-Path $log) | Out-Null

# Add a dated heading. Add-Content adds to the end of the file and never overwrites it.
Add-Content $log "===== $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') =====" -Encoding UTF8

$result = 0                                  # 0 = success; becomes 1 if either loader fails

# Run each loader in turn. They're independent: if one fails, the other still runs.
foreach ($name in 'load_prices.py', 'load_retail.py') {
    Add-Content $log "--- $name" -Encoding UTF8
    $loader = Join-Path $PSScriptRoot $name

    # 2>&1 includes error messages with the normal output,
    # and "$_" turns each line into plain text for the log.
    & $python $loader 2>&1 | ForEach-Object { "$_" } | Add-Content $log -Encoding UTF8
    if ($LASTEXITCODE -ne 0) { $result = 1 }
}

Add-Content $log "Exit code: $result" -Encoding UTF8

# Pass the result on, so Task Scheduler's "Last Run Result" shows failures too.
exit $result
