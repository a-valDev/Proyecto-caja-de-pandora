#Requires -Version 5.1
[CmdletBinding()]
param([string]$ProjectRoot = $PSScriptRoot,[switch]$NoLaunch,[switch]$SkipSystemInstall)
$ErrorActionPreference = 'Stop'
$stage = 'Preflight'
$oldEnvironment = @{}
foreach ($key in @('Path','LIB','BLOOD_CC','BLOOD_STD_STORE','PANDORA_7Z')) {
    $oldEnvironment[$key] = [Environment]::GetEnvironmentVariable($key,'Process')
}
$oldTls = [Net.ServicePointManager]::SecurityProtocol

function Step([string]$Name) {
    $script:stage = $Name
    Write-Host ("\n=== " + $Name + " ===").Replace('\n', [Environment]::NewLine) -ForegroundColor Cyan
}
function Pass([string]$Message) { Write-Host "[PASS] $Message" -ForegroundColor Green }

function Test-Project([string]$Path) {
    if (-not $Path -or -not (Test-Path -LiteralPath $Path -PathType Container)) { return $false }
    foreach ($name in @('engine/package.blood','engine/desktop.blood','frontend/index.html','frontend/assets/bridge.js','desktop/Host.cs')) {
        if (-not (Test-Path -LiteralPath (Join-Path $Path $name) -PathType Leaf)) { return $false }
    }
    return $true
}

function Find-Exe([string]$Name,[string[]]$Candidates) {
    foreach ($item in $Candidates) {
        if ($item -and (Test-Path -LiteralPath $item -PathType Leaf)) {
            return (Resolve-Path -LiteralPath $item).Path
        }
    }
    $command = Get-Command $Name -CommandType Application -ErrorAction SilentlyContinue | Select-Object -First 1
    if ($command) { return $command.Source }
    return $null
}

function Run-Native([string]$File,[string[]]$Arguments) {
    & $File @Arguments
    if ($LASTEXITCODE -ne 0) { throw "Command failed (exit $LASTEXITCODE): $File $($Arguments -join ' ')" }
}

function Refresh-Path {
    $env:Path = (@([Environment]::GetEnvironmentVariable('Path','Machine'),[Environment]::GetEnvironmentVariable('Path','User'),$env:Path) | Where-Object { $_ }) -join ';'
}

function Install-System([string]$Id,[string]$Override = '') {
    if ($SkipSystemInstall) { throw "Missing $Id. Install it or run again without -SkipSystemInstall." }
    $winget = Find-Exe 'winget.exe' @()
    if (-not $winget) { throw "winget not available. Install/update App Installer in Microsoft Store, then rerun. Missing: $Id." }
    Write-Host "Installing $Id via winget. A Windows UAC prompt may appear." -ForegroundColor Yellow
    $arguments = @('install','--exact','--id',$Id,'--source','winget','--accept-package-agreements','--accept-source-agreements')
    if ($Override) { $arguments += @('--override',$Override) }
    Run-Native $winget $arguments
    Refresh-Path
}

function Test-Hash([string]$File,[string]$Sha256) {
    return ((Test-Path -LiteralPath $File -PathType Leaf) -and ((Get-FileHash -LiteralPath $File -Algorithm SHA256).Hash -eq $Sha256))
}

function Get-VerifiedZip([string]$Uri,[string]$Sha256,[string]$Label) {
    $temp = Join-Path $script:cache ("download-" + [Guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory -Path $temp | Out-Null
    $zip = Join-Path $temp 'download.zip'
    try {
        Write-Host "Downloading $Label from its official source..."
        Invoke-WebRequest -UseBasicParsing -Uri $Uri -OutFile $zip
        if (-not (Test-Hash $zip $Sha256)) { throw "SHA256 mismatch: $Label. Download rejected." }
        $expanded = Join-Path $temp 'expanded'
        Expand-Archive -LiteralPath $zip -DestinationPath $expanded
        Remove-Item -LiteralPath $zip -Force
        Pass "$Label ZIP SHA256"
        return $expanded
    } catch {
        Remove-Item -LiteralPath $temp -Recurse -Force -ErrorAction SilentlyContinue
        throw
    }
}
function Install-VerifiedExe([string]$Destination,[string]$Uri,[string]$ZipHash,[string]$ExeName,[string]$ExeHash) {
    if (Test-Hash $Destination $ExeHash) { Pass "$ExeName (verified cached executable)"; return }
    $expanded = Get-VerifiedZip $Uri $ZipHash $ExeName
    try {
        $files = @(Get-ChildItem -LiteralPath $expanded -Recurse -File -Filter $ExeName)
        if ($files.Count -ne 1 -or -not (Test-Hash $files[0].FullName $ExeHash)) { throw "Unexpected release content: $ExeName" }
        Copy-Item -LiteralPath $files[0].FullName -Destination $Destination -Force
    } finally {
        Remove-Item -LiteralPath (Split-Path -Parent $expanded) -Recurse -Force
    }
    Pass "$ExeName (verified official executable)"
}

function Test-BloodVersion([string]$Exe) {
    if (-not $Exe) { return $false }
    $v = (& $Exe --version | Out-String)
    return ($LASTEXITCODE -eq 0 -and $v -match '\b0\.0\.22\b')
}
function Get-Blood {
    $candidate = Find-Exe 'blood.exe' @((Join-Path $env:LOCALAPPDATA 'Programs\Blood\bin\blood.exe'))
    if (Test-BloodVersion $candidate) { return $candidate }
    $portable = Join-Path $script:cache 'Blood-0.0.22'
    $candidate = Join-Path $portable 'bin\blood.exe'
    $store = Join-Path $portable 'share\blood\std-store'
    if (-not (Test-Path -LiteralPath $candidate -PathType Leaf) -or -not (Test-Path -LiteralPath $store -PathType Container)) {
        $expanded = Get-VerifiedZip 'https://github.com/anomalyco/blood/releases/download/v0.0.22/blood-0.0.22-windows-x86_64.zip' '52292dd17861f8f33edab7b8f395e52487d184c5da01c6e2392d2cb2132cfbff' 'Blood 0.0.22'
        $files = @(Get-ChildItem -LiteralPath $expanded -Recurse -File -Filter 'blood.exe' | Where-Object { $_.Directory.Name -eq 'bin' })
        if ($files.Count -ne 1) { throw 'Unexpected Blood release structure.' }
        $source = $files[0].Directory.Parent.FullName
        if (-not (Test-Path -LiteralPath (Join-Path $source 'share\blood\std-store') -PathType Container)) { throw 'Blood standard library missing from official archive.' }
        if (Test-Path -LiteralPath $portable) { $portable += '-' + [Guid]::NewGuid().ToString('N') }
        Move-Item -LiteralPath $source -Destination $portable
        Remove-Item -LiteralPath (Split-Path -Parent $expanded) -Recurse -Force
        $candidate = Join-Path $portable 'bin\blood.exe'
        $store = Join-Path $portable 'share\blood\std-store'
    }
    $env:BLOOD_STD_STORE = $store
    if (-not (Test-BloodVersion $candidate)) { throw 'Blood 0.0.22 cannot execute.' }
    return $candidate
}

function Get-LLVM {
    $candidates = @($env:BLOOD_CC, (Join-Path $env:ProgramFiles 'LLVM\bin\clang.exe'))
    $clang = Find-Exe 'clang.exe' $candidates
    $lld = $null
    if ($clang) { $lld = Find-Exe 'lld-link.exe' @((Join-Path (Split-Path -Parent $clang) 'lld-link.exe')) }
    $valid = $false
    if ($clang -and $lld) {
        $version = (& $clang --version | Out-String)
        if ($LASTEXITCODE -eq 0 -and $version -match 'clang version (\d+)' -and [int]$Matches[1] -ge 16) { $valid = $true }
    }
    if (-not $valid) {
        Install-System 'LLVM.LLVM'
        $clang = Find-Exe 'clang.exe' @((Join-Path $env:ProgramFiles 'LLVM\bin\clang.exe'))
        if (-not $clang) { throw 'clang.exe still missing. Reopen PowerShell and retry.' }
        $lld = Find-Exe 'lld-link.exe' @((Join-Path (Split-Path -Parent $clang) 'lld-link.exe'))
        if (-not $lld) { throw 'lld-link.exe still missing.' }
        $version = (& $clang --version | Out-String)
        if ($LASTEXITCODE -ne 0 -or $version -notmatch 'clang version (\d+)' -or [int]$Matches[1] -lt 16) { throw 'Clang >=16 required.' }
    }
    $env:BLOOD_CC = $clang
    $env:Path = (Split-Path -Parent $clang) + ';' + (Split-Path -Parent $lld) + ';' + $env:Path
    Run-Native $clang @('--version')
    Run-Native $lld @('--version')
    Pass 'LLVM toolchain'
}

function Get-MSVCPaths {
    $vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
    $kits = Join-Path ${env:ProgramFiles(x86)} 'Windows Kits\10\Lib'
    $vc = $null
    if (Test-Path -LiteralPath $vswhere -PathType Leaf) {
        $installation = (& $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath | Select-Object -First 1)
        if ($installation) {
            $vcRoot = Join-Path $installation 'VC\Tools\MSVC'
            if (Test-Path -LiteralPath $vcRoot) {
                $vc = Get-ChildItem -LiteralPath $vcRoot -Directory | Sort-Object { [version]$_.Name } -Descending | Where-Object {
                    Test-Path -LiteralPath (Join-Path $_.FullName 'lib\x64\msvcrt.lib')
                } | Select-Object -First 1
            }
        }
    }
    $sdk = $null
    if (Test-Path -LiteralPath $kits) {
        $sdk = Get-ChildItem -LiteralPath $kits -Directory | Where-Object { $_.Name -match '^\d+\.\d+\.\d+\.\d+$' } | Sort-Object { [version]$_.Name } -Descending | Where-Object {
            (Test-Path -LiteralPath (Join-Path $_.FullName 'um\x64\kernel32.lib')) -and (Test-Path -LiteralPath (Join-Path $_.FullName 'ucrt\x64\ucrt.lib'))
        } | Select-Object -First 1
    }
    if ($vc -and $sdk) {
        $env:LIB = @((Join-Path $vc.FullName 'lib\x64'),(Join-Path $sdk.FullName 'um\x64'),(Join-Path $sdk.FullName 'ucrt\x64'),$env:LIB) -join ';'
        return $true
    }
    # Permit a custom Visual Studio Developer PowerShell environment.
    $libs = @($env:LIB -split ';' | Where-Object { $_ })
    foreach ($name in @('msvcrt.lib','kernel32.lib','ucrt.lib')) {
        $found = $false
        foreach ($lib in $libs) { if (Test-Path -LiteralPath (Join-Path $lib $name)) { $found = $true; break } }
        if (-not $found) { return $false }
    }
    return $true
}

function Test-WebView {
    $guid = '{F3017226-FE2A-4295-8BDF-00C3A9A7E4C5}'
    foreach ($reg in @("HKLM:\SOFTWARE\WOW6432Node\Microsoft\EdgeUpdate\Clients\$guid","HKLM:\SOFTWARE\Microsoft\EdgeUpdate\Clients\$guid","HKCU:\SOFTWARE\Microsoft\EdgeUpdate\Clients\$guid")) {
        $revision = Get-ItemProperty -LiteralPath $reg -Name pv -ErrorAction SilentlyContinue
        if ($revision -and $revision.pv -and $revision.pv -ne '0.0.0.0') { return $true }
    }
    return $false
}

function Invoke-Rpc([string]$Action,[string]$Target,[string]$DataDir) {
    $request = @($Action,$Target,[Guid]::NewGuid().ToString('N'),$DataDir) -join [char]10
    $psi = New-Object System.Diagnostics.ProcessStartInfo
    $psi.FileName = $script:engineExe
    $psi.Arguments = 'ui-rpc'
    $psi.WorkingDirectory = $script:root
    $psi.UseShellExecute = $false
    $psi.CreateNoWindow = $true
    $psi.RedirectStandardInput = $true
    $psi.RedirectStandardOutput = $true
    $psi.RedirectStandardError = $true
    $psi.StandardOutputEncoding = [Text.Encoding]::UTF8
    $proc = New-Object System.Diagnostics.Process
    $proc.StartInfo = $psi
    try {
        [void]$proc.Start()
        $out = $proc.StandardOutput.ReadToEndAsync()
        $err = $proc.StandardError.ReadToEndAsync()
        $bytes = [Text.Encoding]::UTF8.GetBytes($request)
        $proc.StandardInput.BaseStream.Write($bytes,0,$bytes.Length)
        $proc.StandardInput.BaseStream.Close()
        if (-not $proc.WaitForExit(60000)) { throw "Timeout in test RPC: $Action" }
        $stdout = $out.GetAwaiter().GetResult()
        $stderr = $err.GetAwaiter().GetResult()
        if ($proc.ExitCode -ne 0) { throw "RPC $Action failed (exit $($proc.ExitCode)). $stderr" }
        Pass "RPC $Action"
        return $stdout
    } finally { $proc.Dispose() }
}

try {
    Step '1/7 | Windows and source'
    if ($env:OS -ne 'Windows_NT' -or $env:PROCESSOR_ARCHITECTURE -ne 'AMD64') { throw 'Use native Windows x64 PowerShell.' }
    if (-not (Test-Project $ProjectRoot)) { throw 'Invalid source directory. Run Setup.ps1 from the repository.' }
    $root=(Resolve-Path -LiteralPath $ProjectRoot).Path
    $engineDir=Join-Path $root 'engine'
    $bin=Join-Path $engineDir 'bin'
    $engineExe=Join-Path $bin 'pandora.exe'
    $sqlite=Join-Path $bin 'sqlite3.exe'
    $hostDir=Join-Path $root 'desktop-webview'
    $hostExe=Join-Path $hostDir 'PandoraBox.exe'
    $running=Get-Process -Name 'PandoraBox','pandora' -ErrorAction SilentlyContinue | Where-Object { $_.Path -and $_.Path.StartsWith($root+'\',[StringComparison]::OrdinalIgnoreCase) }
    if ($running) { throw 'Close PandoraBox and its operation consoles normally before rebuilding.' }
    $cache=Join-Path $env:LOCALAPPDATA 'PandoraBoxTools'
    New-Item -ItemType Directory -Path $cache,$bin -Force | Out-Null
    [Net.ServicePointManager]::SecurityProtocol=[Net.SecurityProtocolType]::Tls12
    Pass "Project: $root"
    Step '2/7 | Blood and compiler'
    $blood = Get-Blood
    Run-Native $blood @('--version')
    Get-LLVM
    if (-not (Get-MSVCPaths)) {
        Write-Host 'Microsoft C++ Build Tools / Windows SDK missing. Installation may take several GB.' -ForegroundColor Yellow
        Install-System 'Microsoft.VisualStudio.2022.BuildTools' '--wait --passive --norestart --add Microsoft.VisualStudio.Workload.VCTools --includeRecommended'
        if (-not (Get-MSVCPaths)) { throw 'C++ libraries/SDK missing. In Visual Studio Installer, enable Desktop development with C++ (MSVC x64 and Windows SDK), then retry.' }
    }
    Pass 'MSVC and Windows SDK libraries'

    Step '3/7 | 7-Zip and WebView2'
    $seven = Find-Exe '7z.exe' @($env:PANDORA_7Z,(Join-Path $env:ProgramFiles '7-Zip\7z.exe'),(Join-Path ${env:ProgramFiles(x86)} '7-Zip\7z.exe'))
    if (-not $seven) {
        Install-System '7zip.7zip'
        $seven = Find-Exe '7z.exe' @((Join-Path $env:ProgramFiles '7-Zip\7z.exe'),(Join-Path ${env:ProgramFiles(x86)} '7-Zip\7z.exe'))
    }
    if (-not $seven) { throw '7z.exe not found. Install full 7-Zip, not 7za.exe.' }
    $sevenInfo = (& $seven i | Out-String)
    if ($LASTEXITCODE -ne 0) { throw '7-Zip cannot execute.' }
    if ($sevenInfo -notmatch '7-Zip\s+(\d+\.\d+)' -or [version]$Matches[1] -lt [version]'26.06') {
        throw '7-Zip 26.06 or newer is required. Update via winget upgrade --id 7zip.7zip --exact or the official 7-Zip site, then rerun.'
    }
    $env:PANDORA_7Z = $seven
    Pass '7-Zip native provider'
    if (-not (Test-WebView)) { Install-System 'Microsoft.EdgeWebView2Runtime' }
    if (-not (Test-WebView)) { throw 'WebView2 Runtime not detected after installation. Restart Windows if required and rerun.' }
    Pass 'Microsoft Edge WebView2 Runtime'

    Step '4/7 | SQLite and WebView2 SDK'
    Install-VerifiedExe $sqlite 'https://sqlite.org/2026/sqlite-tools-win-x64-3540000.zip' '63cb06e952a83fd140139b008ed5b47496608161c62f8cd17bc96e8beb1de029' 'sqlite3.exe' '1d4dbbc37396c5de744e1a732540b8bc83cd89888f47e86365b726e5a813c5e7'
    Run-Native $sqlite @('--version')

    Step '5/7 | Blood build and unit tests'
    Push-Location -LiteralPath $engineDir
    try {
        Run-Native $blood @('check')
        Run-Native $blood @('test')
        Run-Native $blood @('lint')
        $stagedExe = Join-Path $bin ('pandora-build-' + [Guid]::NewGuid().ToString('N') + '.exe')
        try {
            Run-Native $blood @('build','--dev','-o',$stagedExe)
            if (-not (Test-Path -LiteralPath $stagedExe -PathType Leaf)) { throw 'Compiler did not produce an executable.' }
            Move-Item -LiteralPath $stagedExe -Destination $engineExe -Force
        } finally {
            if (Test-Path -LiteralPath $stagedExe -PathType Leaf) { Remove-Item -LiteralPath $stagedExe -Force }
        }
    } finally { Pop-Location }
    Pass "Engine built: $engineExe"

    Step '6/7 | Native bridge and SQLite smoke tests'
    $fixture = Join-Path ([IO.Path]::GetTempPath()) ('PandoraBox-Test-' + [Guid]::NewGuid().ToString('N'))
    $data = Join-Path $fixture 'catalog'
    New-Item -ItemType Directory -Path $fixture | Out-Null
    $sample = Join-Path $fixture "Sample's documents.txt"
    Set-Content -LiteralPath $sample -Value 'Pandora synthetic test data' -Encoding UTF8
    $originalHash = (Get-FileHash -LiteralPath $sample -Algorithm SHA256).Hash
    [void](Invoke-Rpc 'doctor' '' $data)
    $initial = (Invoke-Rpc 'snapshot' '' $data) | ConvertFrom-Json
    if ($null -eq $initial.PSObject.Properties['vaults'] -or @($initial.vaults).Count -ne 0 -or $null -eq $initial.PSObject.Properties['visibility'] -or $null -eq $initial.PSObject.Properties['activity']) { throw 'Fresh database snapshot incompatible.' }
    [void](Invoke-Rpc 'hide' $sample $data)
    if (-not ((Get-Item -LiteralPath $sample -Force).Attributes -band [IO.FileAttributes]::Hidden)) { throw 'Hidden attribute not set.' }
    [void](Invoke-Rpc 'show' $sample $data)
    if ((Get-Item -LiteralPath $sample -Force).Attributes -band [IO.FileAttributes]::Hidden) { throw 'Hidden attribute not cleared.' }
    if ((Get-FileHash -LiteralPath $sample -Algorithm SHA256).Hash -ne $originalHash) { throw 'Test file changed unexpectedly.' }
    $snap = (Invoke-Rpc 'snapshot' '' $data) | ConvertFrom-Json
    if (@($snap.visibility).Count -ne 1 -or [int]$snap.visibility[0].hidden -ne 0) { throw 'Visibility catalog did not correctly record the test file.' }
    $catalog = Join-Path $data 'pandora.sqlite3'
    if (-not (Test-Path -LiteralPath $catalog -PathType Leaf)) { throw 'Catalog file missing.' }
    $integrity = & $sqlite $catalog 'PRAGMA integrity_check;'
    if ($LASTEXITCODE -ne 0 -or ($integrity -join '') -ne 'ok') { throw 'SQLite integrity check failed.' }
    $schemaVersion = & $sqlite $catalog 'PRAGMA user_version;'
    if ($LASTEXITCODE -ne 0 -or ($schemaVersion -join '') -ne '1') { throw 'Unexpected database schema version.' }
    Pass 'Doctor, real RPC, hide/show, original SHA256 and SQLite integrity'
    Write-Host "Disposable QA files: $fixture"



    Step '7/7 | Build and start desktop'
    $csc=Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
    if (-not (Test-Path -LiteralPath $csc -PathType Leaf)) { throw 'Built-in .NET Framework C# compiler not found.' }
    $sdk=Get-VerifiedZip 'https://api.nuget.org/v3-flatcontainer/microsoft.web.webview2/1.0.4402.50/microsoft.web.webview2.1.0.4402.50.nupkg' 'ce932a5fc2e49a050839434eec3d31f8ff0b7cb8e2ffcc79cb541b256f4b1f2b' 'Microsoft.Web.WebView2 1.0.4402.50'
    $stagedHost=Join-Path $root ('desktop-stage-'+[Guid]::NewGuid().ToString('N'))
    try {
        New-Item -ItemType Directory -Path $stagedHost | Out-Null
        $deps=@(
            @{Path='lib\net462\Microsoft.Web.WebView2.Core.dll'; Hash='e0d7ce1a7cd11f5ba3ca15986eef8fee405b40b72aa69d0fa98030baa910b9e7'},
            @{Path='lib\net462\Microsoft.Web.WebView2.WinForms.dll'; Hash='8427511721a4cb7ada8d0e4466a46ef34106a20f9dfdf51f3ff0b12d969ec494'},
            @{Path='runtimes\win-x64\native\WebView2Loader.dll'; Hash='aab9cedc175f7c4173a864e4d8b5708ccde7a2bd5fd07ea7365e85944e6aaff3'}
        )
        foreach ($dep in $deps) {
            $path=Join-Path $sdk $dep.Path
            if (-not (Test-Hash $path $dep.Hash)) { throw "Unexpected Microsoft SDK component: $($dep.Path)" }
            $sig=Get-AuthenticodeSignature -LiteralPath $path
            if ($sig.Status -ne 'Valid' -or -not $sig.SignerCertificate -or $sig.SignerCertificate.Subject -notmatch 'Microsoft Corporation') { throw "Microsoft signature not validated. Stop and investigate: $($dep.Path)." }
            Copy-Item -LiteralPath $path -Destination $stagedHost
        }
        $stageExe=Join-Path $stagedHost 'PandoraBox.exe'
        $cscArgs=@('/nologo','/target:winexe','/platform:x64','/optimize+','/codepage:65001','/langversion:5',('/out:'+$stageExe),'/r:System.dll','/r:System.Core.dll','/r:System.Drawing.dll','/r:System.Windows.Forms.dll','/r:System.Web.Extensions.dll','/r:Accessibility.dll','/r:System.Runtime.Serialization.dll',('/r:'+(Join-Path $stagedHost 'Microsoft.Web.WebView2.Core.dll')),('/r:'+(Join-Path $stagedHost 'Microsoft.Web.WebView2.WinForms.dll')),(Join-Path $root 'desktop\Host.cs'))
        Run-Native $csc $cscArgs
        if (-not (Test-Path -LiteralPath $stageExe -PathType Leaf)) { throw 'Desktop executable missing.' }
        $ui=Join-Path $stagedHost 'ui'
        New-Item -ItemType Directory -Path (Join-Path $ui 'assets') -Force | Out-Null
        Copy-Item -LiteralPath (Join-Path $root 'frontend\index.html') -Destination $ui
        foreach ($file in @('app.js','bridge.js','icons.js','styles.css')) {
            Copy-Item -LiteralPath (Join-Path $root ('frontend\assets\'+$file)) -Destination (Join-Path $ui 'assets')
        }
        $prior=$null
        if (Test-Path -LiteralPath $hostDir) {
            $prior=Join-Path $root ('desktop-backup-'+[Guid]::NewGuid().ToString('N'))
            Move-Item -LiteralPath $hostDir -Destination $prior
        }
        try { Move-Item -LiteralPath $stagedHost -Destination $hostDir }
        catch { if ($prior -and -not (Test-Path -LiteralPath $hostDir)) { Move-Item -LiteralPath $prior -Destination $hostDir }; throw }
        Pass "Desktop built: $hostExe"
        $demo=Join-Path ([IO.Path]::GetTempPath()) ('PandoraPublicQA-'+[Guid]::NewGuid().ToString('N'))
        New-Item -ItemType Directory -Path $demo | Out-Null
        Set-Content -LiteralPath (Join-Path $demo 'test.txt') -Value 'Disposable test file.'
        Write-Host "Test the desktop with this synthetic folder: $demo"
        if (-not $NoLaunch) {
            $app=Start-Process -FilePath $hostExe -WorkingDirectory $root -PassThru
            Start-Sleep -Seconds 4
            $app.Refresh()
            if ($app.HasExited) { throw 'Desktop closed early. Review the application error dialog.' }
            Pass 'Desktop process started. Verify Local mode in the UI.'
        }
    } finally {
        if (Test-Path -LiteralPath $stagedHost) { Remove-Item -LiteralPath $stagedHost -Recurse -Force }
        Remove-Item -LiteralPath (Split-Path -Parent $sdk) -Recurse -Force
    }
    Write-Host 'Setup completed; run interactive cipher and restore QA with disposable files before trusting real documents.' -ForegroundColor Green
} catch {
    Write-Host "[FAIL] $stage : $($_.Exception.Message)" -ForegroundColor Red
    exit 1
} finally {
    foreach ($key in $oldEnvironment.Keys) { [Environment]::SetEnvironmentVariable($key,$oldEnvironment[$key],'Process') }
    [Net.ServicePointManager]::SecurityProtocol=$oldTls
}
