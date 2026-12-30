# Installs Thews on Windows 10 or 11: powershell -c "irm https://github.com/ulughbeck/thews/releases/latest/download/install.ps1 | iex"
# Thews runs on Linux, so it gets a small one of its own through WSL 2: a Debian with the name Thews. Other ones aren't touched.
# THEWS_RELEASES is another place that has releases. THEWS_FROM is a downloaded thews-VERSION-SYSTEM.tar.gz with its .sha256 beside it.
& {
  $ErrorActionPreference = 'Continue'
  $env:WSL_UTF8 = '1'
  $releases = if ($env:THEWS_RELEASES) { $env:THEWS_RELEASES.TrimEnd('/') } else { 'https://github.com/ulughbeck/thews/releases/latest/download' }
  function Fail($why) { Write-Host "install.ps1: $why" -ForegroundColor Red; throw 'Thews was not installed.' }

  if ([Environment]::OSVersion.Version.Build -lt 19041) { Fail 'Thews needs Windows 11, or Windows 10 from 2020 on.' }
  if ($releases -notmatch '^https://[^\s''"]+$') { Fail 'THEWS_RELEASES must be an https:// address.' }

  # Windows comes with a wsl.exe that only gets the real one, and asks for a key when it's called.
  if (-not (Test-Path "$env:ProgramW6432\WSL\wsl.exe")) {
    Write-Host 'Thews needs WSL, the part of Windows that runs Linux. Windows asks for your permission to install it.'
    try { $p = Start-Process wsl.exe -ArgumentList '--install', '--no-distribution' -Verb RunAs -Wait -PassThru } catch { Fail 'WSL was not installed. You can do it yourself, in a terminal as administrator: wsl --install --no-distribution' }
    if ($p.ExitCode -ne 0) { Fail 'WSL could not be installed. Try it yourself, in a terminal as administrator: wsl --install --no-distribution' }
    Write-Host 'WSL is installed. Restart Windows, and then run the same command again.' -ForegroundColor Yellow
    return
  }

  # Otherwise a window that explains WSL opens on its first use.
  $lxss = 'HKCU:\Software\Microsoft\Windows\CurrentVersion\Lxss'
  if (-not (Test-Path $lxss)) { New-Item -Force $lxss | Out-Null }
  if ($null -eq (Get-ItemProperty $lxss).OOBEComplete) { Set-ItemProperty $lxss OOBEComplete 1 -Type DWord }

  $have = @(wsl.exe --list --quiet) | ForEach-Object { $_.Trim() }
  if ($have -notcontains 'Thews') {
    Write-Host 'Getting a small Linux for Thews...'
    wsl.exe --install Debian --name Thews --no-launch --version 2
    if ($LASTEXITCODE -ne 0) { Fail 'The Linux could not be set up. If WSL was just installed, restart Windows first. If it says that virtualization is off, turn it on in the BIOS.' }
  }

  # On some Ryzen processors, WSL's Linux misreads one feature, and then turns AVX2 off, which Thews needs. Without that feature all is well.
  wsl.exe -d Thews -u root --exec grep -qwE 'avx2|aarch64|asimd' /proc/cpuinfo
  if ($LASTEXITCODE -ne 0) {
    wsl.exe -d Thews -u root --exec sh -c 'dmesg | grep -q "XSAVE consistency problem"'
    if ($LASTEXITCODE -ne 0) { Fail 'Thews needs a processor with AVX2: Intel from 2013 on, or AMD from 2017 on.' }
    Write-Host "WSL has a known problem with your processor: it turns off a feature that Thews needs, AVX2."
    Write-Host "This is fixed with one line in $env:USERPROFILE\.wslconfig. It counts for all your Linux systems in WSL, which restart now."
    if ((Read-Host 'Change it? [y/N]') -notmatch '^(y|yes)$') { Fail 'It needs that line: kernelCommandLine=clearcpuid=xsavec, below [wsl2].' }
    $file = "$env:USERPROFILE\.wslconfig"
    $text = if (Test-Path $file) { [IO.File]::ReadAllText($file) } else { '' }
    if ($text -match '(?im)^\s*kernelCommandLine\s*=') { $text = $text -replace '(?im)^(\s*kernelCommandLine\s*=[^\r\n]*)', '$1 clearcpuid=xsavec' }
    elseif ($text -match '(?im)^\s*\[wsl2\]') { $text = $text -replace '(?im)^(\s*\[wsl2\][^\r\n]*)', "`$1`r`nkernelCommandLine=clearcpuid=xsavec" }
    else { $text = ($text.TrimEnd() + "`r`n`r`n[wsl2]`r`nkernelCommandLine=clearcpuid=xsavec`r`n").TrimStart() }
    [IO.File]::WriteAllText($file, $text)
    wsl.exe --shutdown
    wsl.exe -d Thews -u root --exec grep -qw avx2 /proc/cpuinfo
    if ($LASTEXITCODE -ne 0) { Fail 'That did not bring AVX2 back.' }
  }

  # One user, who isn't root, and everything that Thews and its browser need.
  $setup = @'
set -e
if ! command -v clang >/dev/null || ! command -v curl >/dev/null || [ ! -e /usr/lib/thews-ready ]; then
  export DEBIAN_FRONTEND=noninteractive
  apt-get update -qq
  apt-get install -y -qq --no-install-recommends ca-certificates clang curl fonts-liberation fonts-noto-cjk git libasound2t64 libatk-bridge2.0-0t64 \
    libatk1.0-0t64 libatspi2.0-0t64 libcairo2 libcups2t64 libcurl4t64 libdbus-1-3 libgbm1 libglib2.0-0t64 libnspr4 libnss3 libpango-1.0-0 \
    libssl3t64 libx11-6 libxcb1 libxcomposite1 libxdamage1 libxext6 libxfixes3 libxkbcommon0 libxrandr2 procps tzdata xz-utils >/dev/null
  touch /usr/lib/thews-ready
fi
id thews >/dev/null 2>&1 || useradd --create-home --shell /bin/bash thews
printf '[user]\ndefault=thews\n' > /etc/wsl.conf
'@
  Write-Host 'Installing what Thews needs in it. This takes a few minutes...'
  # Through stdin, so that no quoting gets in the way. Windows PowerShell adds carriage returns.
  $setup.Replace("`r", '') | wsl.exe -d Thews -u root --cd / --exec sh -c "tr -d '\r' | sh"
  if ($LASTEXITCODE -ne 0) { Fail 'The packages could not be installed.' }

  if ($env:THEWS_FROM) {
    $file = (wsl.exe -d Thews -u thews --exec wslpath -a ($env:THEWS_FROM.Replace('\', '/'))).Trim()
    wsl.exe -d Thews -u thews --cd '~' --exec sh -c 'tar -xzOf "$1" ./install.sh | PATH="$HOME/.local/bin:$PATH" sh -s -- "$1"' sh $file
  } else {
    wsl.exe -d Thews -u thews --cd '~' --exec sh -c 'curl -fsSL "$1/install.sh" | PATH="$HOME/.local/bin:$PATH" THEWS_RELEASES="$1" sh' sh $releases
  }
  wsl.exe -d Thews -u thews --exec test -x /home/thews/.local/bin/thews
  if ($LASTEXITCODE -ne 0) { Fail 'See above for the reason.' }

  # The command for Windows. Linux stops when no Windows program uses it, so one that sleeps, without a window, keeps it up.
  $dir = "$env:LOCALAPPDATA\Programs\Thews"
  New-Item -ItemType Directory -Force $dir | Out-Null
  $command = @'
@echo off
rem Thews runs in the Linux called Thews. This hands the command over to it.
setlocal
set WSL_UTF8=1
set "RUN=HKCU\Software\Microsoft\Windows\CurrentVersion\Run"
set "THEWS=wsl.exe -d Thews -u thews --cd ~ --exec /home/thews/.local/bin/thews"
if "%~1"=="" goto up
if "%~1"=="start" goto up
if "%~1"=="restart" goto up
if "%~1"=="stop" goto stop
if "%~1"=="uninstall" goto uninstall
%THEWS% %*
exit /b %ERRORLEVEL%

:up
%THEWS% %*
if errorlevel 1 exit /b %ERRORLEVEL%
wsl.exe -d Thews -u thews --exec pgrep -f "^sleep infinity" >nul 2>&1
if errorlevel 1 start "" /b conhost.exe --headless wsl.exe -d Thews -u thews --exec sleep infinity >nul 2>&1
reg add "%RUN%" /v Thews /d "conhost.exe --headless wsl.exe -d Thews -u thews --cd ~ --exec sh -c \"/home/thews/.local/bin/thews start; exec sleep infinity\"" /f >nul
exit /b 0

:stop
%THEWS% %*
set "CODE=%ERRORLEVEL%"
reg delete "%RUN%" /v Thews /f >nul 2>&1
wsl.exe --terminate Thews >nul
exit /b %CODE%

:uninstall
if "%~2"=="--delete-data" (
  %THEWS% stop
  wsl.exe --unregister Thews >nul || exit /b 1
  echo Thews and its data are gone from this computer.
) else (
  %THEWS% %* || exit /b 1
  wsl.exe --terminate Thews >nul
  echo That folder is in the Linux called Thews. To delete that too: wsl --unregister Thews
)
reg delete "%RUN%" /v Thews /f >nul 2>&1
powershell -NoProfile -Command "$d='%~dp0'.TrimEnd('\'); [Environment]::SetEnvironmentVariable('Path', (([Environment]::GetEnvironmentVariable('Path','User') -split ';' | Where-Object { $_ -and $_ -ne $d }) -join ';'), 'User')"
(goto) 2>nul & rd /s /q "%~dp0"
'@
  [IO.File]::WriteAllText("$dir\thews.cmd", ($command -replace "`r?`n", "`r`n"))
  $path = [Environment]::GetEnvironmentVariable('Path', 'User')
  if (($path -split ';') -notcontains $dir) { [Environment]::SetEnvironmentVariable('Path', (@($path -split ';' | Where-Object { $_ }) + $dir -join ';'), 'User') }
  if (($env:Path -split ';') -notcontains $dir) { $env:Path += ";$dir" }
  Write-Host 'Open a new terminal for that, because this one may not know the command yet.'
}
