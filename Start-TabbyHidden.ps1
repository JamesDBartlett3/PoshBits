function Set-WindowState {

# Source of this function: https://gist.github.com/prasannavl/effd901e2460a651ad2c
	param(
		[Parameter()]
		[ValidateSet('FORCEMINIMIZE', 'HIDE', 'MAXIMIZE', 'MINIMIZE', 'RESTORE',
		'SHOW', 'SHOWDEFAULT', 'SHOWMAXIMIZED', 'SHOWMINIMIZED',
		'SHOWMINNOACTIVE', 'SHOWNA', 'SHOWNOACTIVATE', 'SHOWNORMAL')]
		$State = 'SHOW',
		[Parameter()]
		[IntPtr]$MainWindowHandle = (Get-Process -id $pid).MainWindowHandle
	)

	$WindowStates = @{
		'FORCEMINIMIZE' = 11
		'HIDE' = 0
		'MAXIMIZE' = 3
		'MINIMIZE' = 6
		'RESTORE' = 9
		'SHOW' = 5
		'SHOWDEFAULT' = 10
		'SHOWMAXIMIZED' = 3
		'SHOWMINIMIZED' = 2
		'SHOWMINNOACTIVE' = 7
		'SHOWNA' = 8
		'SHOWNOACTIVATE' = 4
		'SHOWNORMAL' = 1
	}

	$Win32ShowWindowAsync = Add-Type -name "Win32ShowWindowAsync" -namespace Win32Functions -passThru -memberDefinition '
	[DllImport("user32.dll")]
	public static extern bool ShowWindowAsync(IntPtr hWnd, int nCmdShow);
	'
	$Win32ShowWindowAsync::ShowWindowAsync($MainWindowHandle, $WindowStates[($State)]) | Out-Null
	Write-Verbose ("Set Window Style on $MainWindowHandle to $State")

}

function Find-TabbyExecutable {
	$candidates = [System.Collections.Generic.List[string]]::new()

	# Prefer the executable for an already-running Tabby instance.
	foreach ($process in Get-Process Tabby -ErrorAction SilentlyContinue) {
		if ($process.Path) {
			$candidates.Add($process.Path)
		}
	}

	# Resolve Scoop, winget, PATH aliases, and App Execution Aliases through command lookup.
	foreach ($command in Get-Command Tabby,Tabby.exe -All -ErrorAction SilentlyContinue) {
		$path = if ($command.Path) { $command.Path } elseif ($command.Source) { $command.Source }
		if ($path) {
			$candidates.Add($path)
		}
	}

	# Common Scoop locations.
	$scoopRoots = @($env:SCOOP, "$env:USERPROFILE\scoop") | Where-Object { $_ } | Select-Object -Unique
	foreach ($scoopRoot in $scoopRoots) {
		$scoopApps = Join-Path $scoopRoot 'apps'
		if (Test-Path -LiteralPath $scoopApps) {
			foreach ($app in Get-ChildItem -LiteralPath $scoopApps -Directory -Filter 'tabby*' -ErrorAction SilentlyContinue) {
				$candidates.Add((Join-Path $app.FullName 'current\Tabby.exe'))
			}
		}
	}

	# Winget's common per-user install location.
	$candidates.Add("$env:LOCALAPPDATA\Programs\Tabby\Tabby.exe")
	$candidates.Add("$env:LOCALAPPDATA\Microsoft\WindowsApps\Tabby.exe")
	$candidates.Add("$env:LOCALAPPDATA\Microsoft\WinGet\Links\Tabby.exe")

	# Winget package directories, when Tabby is installed as a portable/package asset.
	$wingetRoot = Join-Path $env:LOCALAPPDATA 'Microsoft\WinGet\Packages'
	if (Test-Path -LiteralPath $wingetRoot) {
		foreach ($file in Get-ChildItem -LiteralPath $wingetRoot -Filter 'Tabby.exe' -File -Recurse -ErrorAction SilentlyContinue) {
			$candidates.Add($file.FullName)
		}
	}

	foreach ($candidate in $candidates) {
		if ($candidate -and (Test-Path -LiteralPath $candidate -PathType Leaf)) {
			return (Resolve-Path -LiteralPath $candidate).Path
		}
	}

	throw 'Tabby.exe was not found. Install Tabby with winget or Scoop, or add Tabby to PATH.'
}

# Exit if Tabby is already running.
if (Get-Process Tabby -ErrorAction SilentlyContinue) {
	exit 0
}

# Launch Tabby
$tabby = Find-TabbyExecutable
Start-Process -FilePath $tabby -WorkingDirectory (Split-Path -Parent $tabby) -PassThru | Out-Null

# Wait for Tabby to launch, and then hide the window
[IntPtr]$tabbyMainWindowHandle = [IntPtr]::Zero

# Wait until a Tabby process exposes a main window.
while ($tabbyMainWindowHandle -eq [IntPtr]::Zero) {
	$tabbyProcess = Get-Process Tabby -ErrorAction SilentlyContinue |
		Where-Object { $_.MainWindowHandle -ne [IntPtr]::Zero } |
		Select-Object -First 1

	if ($tabbyProcess) {
		$tabbyMainWindowHandle = $tabbyProcess.MainWindowHandle
	}

	Start-Sleep -Milliseconds 500
}

# Call the Set-WindowState function to hide Tabby's main window
Set-WindowState -State HIDE -MainWindowHandle $tabbyMainWindowHandle
