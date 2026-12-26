# Setup guide: from a spreadsheet to a database and repo

What was done to build this project on 2026-12-19, how, and why, so it can be
repeated with another dataset. Run the commands in PowerShell.

**You need:** SQL Server running locally, `sqlcmd`, ODBC Driver 18 for SQL Server,
Python 3.14, and Git.

## Step 1: Look at the data before building anything
Questions to answer about any new dataset:

| Question | Answer here |
|----------|-------------|
| What does one row mean? | One trading date |
| Is anything duplicated? | No duplicate dates |
| Are there blanks? What do they mean? | Yes: EIA's file has no price for that date |
| Are any dates missing? | Yes, many, mostly 1994-2006 (see below) |
| What are the units? | Crude is per barrel, the rest per gallon |
| Are the extreme values real? | WTI at -36.98 on 2020-04-20 is real |
| Where does it come from, and how often is it updated? | EIA; see step 7 |

**Count rows per year to find missing days.** We missed this at first and found it later,
during analysis. A full year has about 250 trading days, but some years have far fewer:

| Year | WTI crude | Gulf Coast gasoline | Days with both |
|------|----------:|--------------------:|---------------:|
| 1999 | 165 | 137 | 97 |
| 2003 | 139 | 185 | 108 |
| 2012 | 252 | 250 | 250 |

The gaps are in EIA's file, and we don't know the cause. They matter because a "30-day"
moving average in SQL counts rows, not days. `sql\06_crude_vs_gasoline.sql` shows one way
to handle that. This query counts the prices per year for one series:

```sql
SELECT YEAR(PriceDate) AS PriceYear,
       COUNT(WtiPerBarrel) AS PriceCount   -- COUNT(column) skips NULLs; COUNT(*) would not
FROM dbo.CrudeOil
GROUP BY YEAR(PriceDate)
ORDER BY PriceYear;
```

**Compare it with a second copy if you can.** EIA offers this data as both `.xlsx`
and `.xls`. Comparing them turned up six prices that are exactly $1.00 higher in
the `.xlsx`:

| Date | Series | `.xlsx` | `.xls` | Day before | Day after |
|------|--------|--------:|-------:|-----------:|----------:|
| 2013-11-21 | Heating oil, NY Harbor | 3.996 | 2.996 | 2.940 | 3.022 |
| 2013-11-22 | Diesel, Los Angeles | 3.996 | 2.996 | 2.965 | 2.992 |
| 2013-12-09 | Heating oil, NY Harbor | 3.998 | 2.998 | 3.043 | 3.012 |
| 2013-12-19 | Diesel, Los Angeles | 3.997 | 2.997 | 2.945 | 3.043 |
| 2013-12-24 | Diesel, Gulf Coast | 3.995 | 2.995 | 2.973 | 3.012 |
| 2013-12-31 | Diesel, Gulf Coast | 3.997 | 2.997 | 2.975 | 2.918 |

The `.xls` values fit the days around them, so the `.xls` is our source. This is
our conclusion from the pattern; EIA has not confirmed it. The `.xls` also rounds
11 WTI prices to the cent (for example 37.22 instead of 37.215).

## Step 2: Create the folders
```powershell
cd C:\Users\kyobu\Projects
mkdir eia-petroleum-prices        # lowercase-with-hyphens, same name as the repo
cd eia-petroleum-prices
mkdir sql, python, docs, data
```
All the remaining commands run from inside this folder.

## Step 3: Write the repo files
- `README.md`: for people. What the project is and how to use it.
- `CLAUDE.md`: for Claude Code. Environment, conventions, and data warnings.
- `.gitignore`: what git must skip. Create it **before** the first commit, because
  a file that has been committed stays in the history even if you delete it later.

## Step 4: Create the database
```powershell
sqlcmd -S localhost -E -C -b -i sql\01_create_database.sql
sqlcmd -S localhost -E -C -b -i sql\02_create_tables.sql
sqlcmd -S localhost -E -C -b -i sql\03_create_view.sql
```
| Option | Meaning |
|--------|---------|
| `-S localhost` | Server to connect to |
| `-E` | Sign in with your Windows account |
| `-C` | Trust the server's self-signed certificate |
| `-b` | Stop and report failure if there's an error |
| `-i` | The script file to run |

You can also open each file in SSMS and press F5. The design choices are explained
in the comments in each script.

## Step 5: Set up Python
A virtual environment (`.venv`) is a private copy of Python for one project, so its
packages can't conflict with another project's.
```powershell
py -3.14 -m venv .venv
.\.venv\Scripts\python.exe -m pip install -r python\requirements.txt
```

## Step 6: Load the data and check it
```powershell
.\.venv\Scripts\python.exe python\load_prices.py
sqlcmd -S localhost -E -C -b -W -i sql\04_verify_load.sql
```
`load_prices.py` downloads the file, checks it, and puts it in **staging** tables.
It then inserts new dates, updates revised prices, verifies, and saves. If any part
fails, the whole run is undone.

First load: 85,021 prices through 2026-12-15.

| Table | Rows |
|-------|-----:|
| CrudeOil | 10,259 |
| ConventionalGasoline | 9,948 |
| RbobGasoline | 5,669 |
| HeatingOil | 8,849 |
| UlsdDiesel | 6,826 |
| JetFuel | 8,100 |
| Propane | 8,175 |

How it was tested:
1. Ran it twice. The second run inserted 0 and updated 0, so repeat runs are safe.
2. Deleted three dates and changed two prices. The next run repaired all five.
3. Forced an error partway through. Nothing from that run was saved.
4. Compared every price in the database with the source file. All 85,021 matched.

## Step 7: Keep it up to date
Run `load_prices.py` again. EIA's file always contains the full history, so the same
script handles the first load and every refresh.

**Why not web scraping?** Scraping means pulling values out of a web page's HTML, and
it breaks when the page layout changes. Look for options in this order:
1. A file at a fixed web address (what we use).
2. An API. [EIA's API](https://www.eia.gov/opendata/documentation.php) needs a free
   key and returns up to 5,000 rows per request.
3. Scraping, only if there's no file or API. Check the site's terms first.

**When to run it:** the workbook's Contents tab lists the next release date. The file
downloaded on 2026-12-19 was released 12/16, with the next release on 12/23.

### Schedule it
Windows Task Scheduler runs `python\refresh_prices.ps1` every day at 6:00 PM. That script
runs both loaders and adds the result to `logs\refresh.log`. A run with no new data changes
nothing, so running daily is safe. If EIA posts late, or a run is missed, the next day's run
catches up.

**Why daily and not weekly?** It started as weekly (Thursdays, the day after EIA's usual
Wednesday spot release). On 2026-12-24 the laptop was asleep at 6:00 PM. It woke for a few
seconds at 7:36 PM, the task started, and Windows stopped it when the PC went back to sleep
(result 267014, "task terminated"). Windows counted that as a run, so a weekly schedule would
not have retried for a full week. Daily limits a missed run to one day.

```powershell
# WHAT to run: the script, in a hidden window. Change the path if your folder is elsewhere.
$action = New-ScheduledTaskAction -Execute 'powershell.exe' -Argument '-NoProfile -NonInteractive -WindowStyle Hidden -File "C:\Users\kyobu\Projects\eia-petroleum-prices\python\refresh_prices.ps1"'

# WHEN to run it
$trigger = New-ScheduledTaskTrigger -Daily -At '6:00 PM'

# HOW: catch up after a missed run, wake the PC if it's asleep, wait for a network,
# allow battery power, stop after 30 minutes
$settings = New-ScheduledTaskSettingsSet -StartWhenAvailable -WakeToRun -RunOnlyIfNetworkAvailable -AllowStartIfOnBatteries -DontStopIfGoingOnBatteries -ExecutionTimeLimit (New-TimeSpan -Minutes 30)

# Save it in Task Scheduler
Register-ScheduledTask -TaskName 'EIA Petroleum Weekly Refresh' -Action $action -Trigger $trigger -Settings $settings -Description 'Downloads EIA spot prices and refreshes the eiaPetroleum database.'
```

Managing the task:

| To do this | Run this |
|------------|----------|
| Run it now | `Start-ScheduledTask 'EIA Petroleum Weekly Refresh'` |
| See the last result (0 = success) and next run | `Get-ScheduledTaskInfo 'EIA Petroleum Weekly Refresh'` |
| Read the latest log entries | `Get-Content logs\refresh.log -Tail 15` |
| Pause it | `Disable-ScheduledTask 'EIA Petroleum Weekly Refresh'` |
| Resume it | `Enable-ScheduledTask 'EIA Petroleum Weekly Refresh'` |
| Remove it for good | `Unregister-ScheduledTask 'EIA Petroleum Weekly Refresh'` |

Things to know:
- You must be signed in to Windows. A locked screen is fine.
- If the computer is asleep at 6:00 PM, `-WakeToRun` asks Windows to wake it. This only works
  when it's plugged in: the Balanced power plan allows wake timers on AC power but not on
  battery (check with `powercfg /query SCHEME_CURRENT SUB_SLEEP RTCWAKE`). On laptops with
  Modern Standby, waking this way isn't always reliable.
- If the computer is off or still asleep, the task runs once it's available again. If it is
  stopped partway (for example, the PC goes back to sleep), it won't retry until the next day.
- There is no alert if a run fails, so check the log now and then. A failed run leaves the database unchanged.
- Moving or renaming the project folder breaks the task, because it uses the full path.

### Adding a second source: retail prices
Spot prices are wholesale. To compare them with what drivers pay, we added EIA's weekly pump
prices. The steps were the same as before:

1. **Check the data first.** 42 series, all dated Mondays, with only three short gaps:
   U.S. regular (12/10/1990 to 1/14/1991), Miami (9/11/2017), and Houston (7/8/2024).
2. **Create the table:**
   ```powershell
   sqlcmd -S localhost -E -C -b -i sql\07_create_retail_table.sql
   ```
3. **Load it:**
   ```powershell
   .\.venv\Scripts\python.exe python\load_retail.py
   ```
   First load: 63,419 prices through 2026-12-14.
4. **Add it to the weekly refresh.** `refresh_prices.ps1` now runs both loaders. If one fails,
   the other still runs. The scheduled task didn't need to change, because it runs the same script.

5. **Create the view that compares pump and spot prices** (used by Power BI):
   ```powershell
   sqlcmd -S localhost -E -C -b -W -i sql\09_create_pump_vs_spot_view.sql
   ```
   It also prints the average markup by year, to check against your Power BI visual.

**Why one long table this time?** The spot tables have one column per location. Doing that here
would take 42 columns. With one row per date per series, Fuel, Grade, and Area become simple
filters. The tradeoff is that areas overlap, so always filter before averaging.

## Step 8: Create the git repo
```powershell
git init -b main                  # start a repo with a branch called main
git status                        # check the list: no data files, .venv, or secrets
git add .                         # stage everything not ignored
git commit -m "Initial setup: EIA petroleum price database and load script"
```
Then publish it to GitHub. This makes it visible online, so review the files first:
```powershell
gh repo create eia-petroleum-prices --public --source . --remote origin --push
```
