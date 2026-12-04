#Requires -Version 5.1
[CmdletBinding()]
param([switch] $DryRun)

$android = [IO.Path]::GetFullPath((Join-Path $PSScriptRoot '../flutter/android'))
$wrapper = Join-Path $android 'gradlew.bat'
$processNames = '^(javaw?|dart(vm)?|flutter|node)$'

function Get-ProcessInventory {
    try {
        Get-CimInstance Win32_Process -ErrorAction Stop |
            Where-Object { [IO.Path]::GetFileNameWithoutExtension($_.Name) -match $processNames } |
            ForEach-Object {
                [pscustomobject]@{
                    Name = [IO.Path]::GetFileNameWithoutExtension($_.Name)
                    Id = [int] $_.ProcessId
                    CommandLine = $_.CommandLine
                    WorkingBytes = [long] $_.WorkingSetSize
                    PrivateBytes = [long] $_.PrivatePageCount
                }
            }
    } catch {
        Get-Process -ErrorAction SilentlyContinue |
            Where-Object ProcessName -Match $processNames |
            ForEach-Object {
                [pscustomobject]@{
                    Name = $_.ProcessName
                    Id = $_.Id
                    CommandLine = $null
                    WorkingBytes = $_.WorkingSet64
                    PrivateBytes = $_.PrivateMemorySize64
                }
            }
    }
}

function Write-MemorySnapshot($Processes, [string] $Label) {
    Write-Host "`n$Label"
    $Processes | ForEach-Object {
        $role = $_.Name
        switch -Regex ($_.CommandLine) {
            'org\.gradle\.launcher\.daemon\.bootstrap\.GradleDaemon\s+([\w.-]+)' { $role = "Gradle daemon $($Matches[1])"; break }
            'KotlinCompileDaemon' { $role = 'Kotlin daemon'; break }
            'GradleWrapperMain|org\.gradle\.launcher\.GradleMain|GradleWorkerMain' { $role = 'Gradle client/worker'; break }
            'flutter_tools\.snapshot|flutter_tools\.dart' { $role = 'Flutter tool'; break }
        }
        [pscustomobject]@{
            PID = $_.Id
            Role = $role
            WorkingMiB = [math]::Round($_.WorkingBytes / 1MB, 1)
            PrivateMiB = [math]::Round($_.PrivateBytes / 1MB, 1)
        }
    } | Sort-Object WorkingMiB -Descending | Format-Table -AutoSize | Out-Host
    $working = ($Processes | Measure-Object WorkingBytes -Sum).Sum
    $private = ($Processes | Measure-Object PrivateBytes -Sum).Sum
    Write-Host ('Totals across listed processes: {0:N1} MiB working set, {1:N1} MiB private bytes.' -f ($working / 1MB), ($private / 1MB))
}

function Get-GradleStatus {
    $lines = & $wrapper --status 2>&1
    if ($LASTEXITCODE -ne 0) { throw 'Gradle --status failed. Check JAVA_HOME and the wrapper.' }
    if ($lines -match '^\s*No Gradle daemons are running\.') { return }
    if (-not ($lines -match '^\s*PID\s+STATUS\s+INFO\s*$')) { throw 'Unrecognized Gradle status output.' }
    $rows = @($lines | ForEach-Object {
        if ($_ -match '^\s*(\d+)\s+(\S+)\s+(.+)$' -and $Matches[2] -ne 'STOPPED') {
            [pscustomobject]@{ Id = [int] $Matches[1]; State = $Matches[2]; Version = $Matches[3].Trim() }
        }
    })
    $rows
}

function Test-ProjectDaemon([int] $DaemonId) {
    $log = Join-Path $gradleHome "daemon/$version/daemon-$DaemonId.out.log"
    if (-not (Test-Path -LiteralPath $log -PathType Leaf)) { return $false }
    $requests = @(Select-String -LiteralPath $log -Pattern 'Received command: Build\{[^}]*currentDir=([^}]+)\}' -ErrorAction Stop)
    if ($requests.Count -eq 0) { return $false }
    foreach ($request in $requests) {
        if ([IO.Path]::GetFullPath($request.Matches[0].Groups[1].Value) -ine $android) { return $false }
    }
    return $true
}

function Get-CleanupPlan {
    $rows = @(Get-GradleStatus)
    foreach ($row in $rows) {
        $row | Add-Member -NotePropertyName ProjectOnly -NotePropertyValue (Test-ProjectDaemon $row.Id)
    }
    $rows | Format-Table Id, State, Version, ProjectOnly -AutoSize | Out-Host
    $unsafe = @($rows | Where-Object { $_.State -ne 'IDLE' -or $_.Version -ne $version -or -not $_.ProjectOnly })
    if ($unsafe.Count) { throw 'At least one daemon is busy, shared with another project, or has unverified ownership. Cleanup skipped.' }

    $processes = @(Get-ProcessInventory)
    $daemonPattern = 'org\.gradle\.launcher\.daemon\.bootstrap\.GradleDaemon\s+' + [regex]::Escape($version) + '(?:\s|$)'
    foreach ($row in $rows) {
        if (-not ($processes | Where-Object { $_.Id -eq $row.Id -and $_.CommandLine -match $daemonPattern })) {
            throw 'Could not corroborate every reported daemon using Windows process metadata. Cleanup skipped.'
        }
    }
    if ($rows.Count -and ($processes | Where-Object {
        ($_.Name -match '^(javaw?|dart(vm)?|flutter)$' -and -not $_.CommandLine) -or
        $_.CommandLine -match 'GradleWrapperMain|org\.gradle\.launcher\.GradleMain|GradleWorkerMain|flutter_tools\.(snapshot|dart)"?\s+.*\b(run|attach|daemon|build)\b'
    })) { throw 'A build, Flutter/IDE session, or uninspectable JVM/Dart process is present. Cleanup skipped.' }
    $rows
}

$before = @(Get-ProcessInventory)
Write-MemorySnapshot $before 'Before cleanup'
$stopped = @()
try {
    $properties = Join-Path $android 'gradle/wrapper/gradle-wrapper.properties'
    $distribution = Get-Content -LiteralPath $properties -ErrorAction Stop |
        Where-Object { $_ -match '^distributionUrl=.*[/]gradle-([\w.-]+)-(bin|all)\.zip$' } |
        Select-Object -First 1
    if ($distribution -notmatch '^distributionUrl=.*[/](gradle-([\w.-]+)-(?:bin|all))\.zip$') {
        throw 'Could not read the Gradle wrapper distribution.'
    }
    $distributionName = $Matches[1]
    $version = $Matches[2]
    $jvmOptions = @($env:GRADLE_OPTS, $env:JAVA_OPTS, $env:JAVA_TOOL_OPTIONS, $env:JDK_JAVA_OPTIONS, $env:_JAVA_OPTIONS)
    if ($jvmOptions -match '(?i)-Dgradle\.user\.home|@\S+') { throw 'JVM options may redirect Gradle user home. Cleanup skipped.' }
    $gradleHome = if ($env:GRADLE_USER_HOME) { $env:GRADLE_USER_HOME } else { Join-Path $env:USERPROFILE '.gradle' }
    if ($gradleHome -notmatch '^(?:[A-Za-z]:[\\/]|\\\\)') { throw 'Gradle user home must be an absolute path.' }
    $distCache = Join-Path $gradleHome "wrapper/dists/$distributionName"
    if (-not (Get-ChildItem -LiteralPath $distCache -Filter "$distributionName.zip.ok" -Recurse -File -ErrorAction SilentlyContinue |
        Select-Object -First 1)) { throw 'The project wrapper distribution is not cached. Cleanup skipped.' }

    Push-Location -LiteralPath $android -ErrorAction Stop
    try {
        Write-Host "`nGradle $version daemon status (ProjectOnly is inferred from build requests in daemon logs)"
        $plan = @(Get-CleanupPlan)
        if (-not $plan.Count) {
            Write-Host 'No eligible project daemons found.'
        } elseif ($DryRun) {
            Write-Host "Dry run: would request a Gradle stop for $($plan.Count) verified idle daemon(s)."
        } else {
            # --stop covers the entire version in this registry. Recheck scope and
            # activity immediately before calling it.
            $confirmed = @(Get-CleanupPlan)
            if (($plan.Id -join ',') -ne ($confirmed.Id -join ',')) { throw 'The daemon set changed. Cleanup skipped.' }
            & $wrapper --stop
            if ($LASTEXITCODE -ne 0) { throw 'Gradle --stop failed. Inspect the wrapper output above.' }
            $stopped = @($confirmed.Id)
            Wait-Process -Id $stopped -Timeout 10 -ErrorAction SilentlyContinue
        }
    } finally {
        Pop-Location
    }
} catch {
    Write-Warning $_.Exception.Message
} finally {
    $after = @(Get-ProcessInventory)
    Write-MemorySnapshot $after 'After cleanup'
    $afterIds = @($after.Id)
    $released = ($before | Where-Object { $_.Id -in $stopped -and $_.Id -notin $afterIds } |
        Measure-Object WorkingBytes -Sum).Sum
    Write-Host ('Approximate RAM released by confirmed daemon exits: {0:N1} MiB of prior working sets (shared pages may remain resident).' -f ($released / 1MB))
}
