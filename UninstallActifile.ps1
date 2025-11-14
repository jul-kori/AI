
# Actifile Powershell Uninstall Script for RMM

# Append messages and errors to installation top the following log file... 
$DebugLog = Join-Path $Env:TMP ActifileUninstall.log

function Get-TimeStamp {
    return "[{0:yyyy/MM/dd} {0:HH:mm:ss}]" -f (Get-Date)
}

function LogMessage ($msg) {
    Add-Content $DebugLog "$(Get-TimeStamp) $msg"
    Write-Host "$(Get-TimeStamp) $msg"
}

# Check if we have admin privileges 
function CheckAdmin {
    $oIdent= [Security.Principal.WindowsIdentity]::GetCurrent()
    $oPrincipal = New-Object Security.Principal.WindowsPrincipal($oIdent)
    if(!$oPrincipal.IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator )){
        $err = "Please start script with Administrator rights - Quitting!"
        LogMessage $err
        throw $ScriptFailed + " " + $err
        exit 1
    }
}

# Check if product already installed 
function Check-Actifile-Installed {
    $ProductRegKey = "HKLM:\SOFTWARE\Wow6432Node\Microsoft\Windows\CurrentVersion\Uninstall\`{0D13F554-E542-4590-AACB-AA60CAE75A64`}"
    if (! (Test-Path $ProductRegKey)){
        $err = "Product Not Installed - Quitting!"
        LogMessage $err
        throw $ScriptFailed + " " + $err
    } else {
        LogMessage "Actifile installed - continuing..." 
    }
} 

# Uninstall Actifile using the WMI object
function Uninstall-Actifile {
	LogMessage "Retrieving the WMI object for the Actifile installation - it may take some time...."
	$vPackage = Get-WmiObject Win32_Product -Filter "Name='Actifile Agent'"
	LogMessage "Rettrieved the WMI object: $vPackage"
	LogMessage "Now uninstalling..." 
	$vPackage.Uninstall()
}

function Delete-Filter-Driver($DriverName, $DriverFileName) {
		$FilterServiceObject = Get-WmiObject -Class Win32_BaseService -Filter "Name='$DriverName'"
		$DriverPath = $Env:SystemRoot + "\System32\drivers\" + $DriverFileName
		if ($FilterServiceObject.Length -gt 0 -or (Test-Path $DriverPath)) {
			LogMessage "Driver service for filter '$DriverName' found - unloading the filter and deleting the associated driver service..."
			fltmc unload $DriverName
			if ($FilterServiceObject.Length -gt 0) {$FilterServiceObject.delete()}
#			sc.exe delete "$DriverName"
			if ((Test-Path $DriverPath)){ 
				LogMessage "Detected '$DriverPath' filter driver file - proceeding to delete it"
				remove-item -Path $DriverPath -Force
				if ((Test-Path $DriverPath))   {
					$err = "Failed to Unload and Delete Driver - Quitting"
					LogMessage $err
					throw $ScriptFailed + " " + $err
					exit 1
				}
			}
		LogMessage "$DriverName filter driver unloaded and deleted - continuing..."		
    } else {
    LogMessage "$DriverName filter driver not found - continuing..." 
    }

}

function Force-Service-Stop($ServiceName) {
		LogMessage "Stopping service: '$ServiceName' using admin privileges"
		Stop-Service "$ServiceName"
		LogMessage "Set the service: '$ServiceName' startup type to manual"
		Set-Service -Name "$ServiceName" -StartupType Manual
		$arrService = Get-Service -Name $ServiceName
		if ($arrService.Status -eq "Running"){
		    $err = "Failed to Stop '$ServiceName' - Quitting"
            LogMessage $err
            throw $ScriptFailed + " " + $err
            exit 1
		}else {
		LogMessage "Service: '$ServiceName' stopped successfully - continuing"
		}	
}


try {
    LogMessage "Actifile Uninstallation Script"
    LogMessage "v0.12" 

    # Check that we have administration privileges and that Actifile is installed
	CheckAdmin
	Check-Actifile-Installed
	
	# Step 1: Stop the Actifile Agents (overriding the need for the uninstall key using advanced privileges)	

	Force-Service-Stop "Actifile Updater"
	Force-Service-Stop "Actifile Agent"

	# Note - if the Actifile Agent fails to stop even after a few minutes - killing the process almost always works 
	# Stop-Process -Name AFAgentService -Force 

	Stop-Process -Name AFAgentServiceManager -Force -ErrorAction SilentlyContinue

	# Step 3: Unload and delete the minifilter types
	Delete-Filter-Driver "EaseFilter" "EaseFlt.sys"
	Delete-Filter-Driver "Actifile" "Actifile.sys"

	# Step 4: Uninstall Actifile
    Uninstall-Actifile
}

catch {
    $ErrorMessage = $_.Exception.Message
    LogMessage $ErrorMessage
    exit 1
}