[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('Export','Verify','ResumeExport','ResetClone','Restore','VerifyRetirement','RestoreRetired','TestRollback','CompareFenced','CaptureRetirementSchema')][string]$Action,
    [Parameter(Mandatory)][ValidatePattern('^[A-Za-z0-9_-]{1,60}$')][string]$Release,
    [string]$PostgresBin
)
$ErrorActionPreference = 'Stop'
if (-not $IsWindows) { throw 'This account vault uses Windows current-user DPAPI.' }
$base = Join-Path $env:LOCALAPPDATA 'Yalla5roga/private-releases/database-v2'
$dir = Join-Path $base $Release
$principal = [Security.Principal.WindowsIdentity]::GetCurrent().User
$keyPath = Join-Path $dir 'key.dpapi'
if ($Action -eq 'Export') {
    New-Item -ItemType Directory -Path $base -Force | Out-Null
    New-Item -ItemType Directory -Path $dir -ErrorAction Stop | Out-Null
    $acl = [Security.AccessControl.DirectorySecurity]::new()
    $acl.SetAccessRuleProtection($true, $false)
    $acl.SetOwner($principal)
    $rule = [Security.AccessControl.FileSystemAccessRule]::new($principal,'FullControl','ContainerInherit,ObjectInherit','None','Allow')
    $acl.AddAccessRule($rule)
    Set-Acl -LiteralPath $dir -AclObject $acl
}
$acl = Get-Acl -LiteralPath $dir
$entries = @($acl.GetAccessRules($true,$true,[Security.Principal.SecurityIdentifier]))
if (-not $acl.AreAccessRulesProtected -or $entries.Count -ne 1 -or $entries[0].IdentityReference -ne $principal -or
    $acl.GetOwner([Security.Principal.SecurityIdentifier]) -ne $principal) { throw 'Private vault ACL verification failed.' }
if ($Action -eq 'Export') {
    $key = [Convert]::ToBase64String([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
    $sealed = ConvertFrom-SecureString (ConvertTo-SecureString $key -AsPlainText -Force)
    [IO.File]::WriteAllText($keyPath,$sealed)
}
$key = ConvertFrom-SecureString (ConvertTo-SecureString ([IO.File]::ReadAllText($keyPath))) -AsPlainText
try {
    $env:YALLA_V2_ARCHIVE_KEY = $key
    if ($Action -in 'TestRollback','CompareFenced') {
        if (-not $PostgresBin) { throw 'TestRollback requires the PostgreSQL 18 binary directory.' }
        $scratch = Join-Path $dir ('rollback-test-' + [guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $scratch | Out-Null
        $cluster = Join-Path $scratch 'cluster'
        $bootstrap = Join-Path $scratch 'bootstrap'
        $env:YALLA_V2_TEST_PASSWORD = [Convert]::ToBase64String([Security.Cryptography.RandomNumberGenerator]::GetBytes(32))
        [IO.File]::WriteAllText($bootstrap, $env:YALLA_V2_TEST_PASSWORD)
        $running = $false
        try {
            & (Join-Path $PostgresBin 'initdb.exe') --pgdata $cluster --username postgres --auth scram-sha-256 --pwfile $bootstrap --locale C --encoding UTF8 --no-sync 2>&1 | Out-Null
            if ($LASTEXITCODE) { throw 'Private rollback test cluster initialization failed.' }
            Remove-Item -LiteralPath $bootstrap
            $listener = [Net.Sockets.TcpListener]::new([Net.IPAddress]::Loopback,0)
            $listener.Start()
            $env:YALLA_V2_TEST_PORT = $listener.LocalEndpoint.Port.ToString()
            $listener.Stop()
            $port = $env:YALLA_V2_TEST_PORT
            # Redirect pg_ctl to files: the background postmaster can inherit a pipe
            # and keep PowerShell waiting for EOF after pg_ctl has already exited.
            $startArgs = @('start','-w','-t','30','-D',('"{0}"' -f $cluster),
                '-l',('"{0}"' -f (Join-Path $scratch 'server.log')),
                '-o',('"-h 127.0.0.1 -p {0} -c log_min_error_statement=panic -c log_parameter_max_length_on_error=0"' -f $port))
            $startProcess = Start-Process -FilePath (Join-Path $PostgresBin 'pg_ctl.exe') -ArgumentList $startArgs -WindowStyle Hidden -PassThru -RedirectStandardOutput (Join-Path $scratch 'startup.out') -RedirectStandardError (Join-Path $scratch 'startup.err')
            if (-not $startProcess.WaitForExit(45000) -or $startProcess.ExitCode) { throw 'Private rollback test cluster startup failed.' }
            $running = $true
            & node (Join-Path $PSScriptRoot 'accounts.mjs') $Action $dir $PostgresBin
            if ($LASTEXITCODE) { throw 'Private rollback rehearsal failed.' }
        } finally {
            if ($running) {
                & (Join-Path $PostgresBin 'pg_ctl.exe') stop -w -t 40 -m fast -D $cluster 2>&1 | Out-Null
                if ($LASTEXITCODE) { throw 'Private test cluster did not stop. Its data directory was retained.' }
            }
            $resolved = (Resolve-Path -LiteralPath $scratch).Path
            if ([IO.Path]::GetDirectoryName($resolved) -cne (Resolve-Path -LiteralPath $dir).Path -or
                [IO.Path]::GetFileName($resolved) -cnotmatch '^rollback-test-[a-f0-9]{32}$') { throw 'Unexpected test directory.' }
            Remove-Item -LiteralPath $resolved -Recurse -Force
            Remove-Item Env:YALLA_V2_TEST_PASSWORD,Env:YALLA_V2_TEST_PORT -ErrorAction SilentlyContinue
        }
        return
    }
    & node (Join-Path $PSScriptRoot 'accounts.mjs') $Action $dir $PostgresBin
    if ($LASTEXITCODE) { throw 'Account operation did not complete. See its sanitized diagnostic.' }
} finally {
    Remove-Item Env:YALLA_V2_ARCHIVE_KEY -ErrorAction SilentlyContinue
    Remove-Variable key,sealed -ErrorAction SilentlyContinue
}
