# refresh_prices.ps1
# Purpose : Run load_prices.py and keep a log. Windows Task Scheduler runs this weekly,
#           when nobody is watching the screen, so the log is how you see what happened.
# Run it  : .\python\refresh_prices.ps1

# $PSScriptRoot is the folder this script is in (python\), so its parent is the project folder.
$project = Split-Path $PSScriptRoot -Parent
$python  = Join-Path $project '.venv\Scripts\python.exe'
$loader  = Join-Path $project 'python\load_prices.py'
$log     = Join-Path $project 'logs\refresh.log'

# Create logs\ the first time. -Force means "no error if it already exists".
New-Item -ItemType Directory -Force (Split-Path $log) | Out-Null

# Add a dated heading. Add-Content adds to the end of the file and never overwrites it.
Add-Content $log "===== $(Get-Date -Format 'yyyy-MM-dd HH:mm:ss') =====" -Encoding UTF8

# Run the loader. 2>&1 includes error messages with the normal output,
# and "$_" turns each line into plain text for the log.
& $python $loader 2>&1 | ForEach-Object { "$_" } | Add-Content $log -Encoding UTF8
$result = $LASTEXITCODE                      # 0 = success, anything else = failure

Add-Content $log "Exit code: $result" -Encoding UTF8

# Pass the result on, so Task Scheduler's "Last Run Result" shows failures too.
exit $result
