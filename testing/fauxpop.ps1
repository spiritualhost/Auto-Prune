#Test script to guarantee functionality
$ErrorActionPreference = "Stop"

#Install dependencies
if (! (Get-Module -ListAvailable -Name PsToml)) {
    #Silently install the NuGet provider if missing (prevents the NuGet prompt)
    Install-PackageProvider -Name NuGet -MinimumVersion 2.8.5.201 -Scope CurrentUser -Force -Confirm:$false | Out-Null

    #Silently install the module (bypasses the untrusted repository prompt)
    Install-Module -Name PSToml -Scope CurrentUser -Force -Confirm:$false -AllowClobber
}

#Random file generation
function New-TestFiles {
    param (
        [string]$Directory,
        [bool]$CreateFiles
    )

    if ($CreateFiles) {
        New-Item "$Directory\$(New-Guid)" -ItemType File | Out-Null
        return 1
    } else {
        return 0
    }

}

#Check if the test directory exists and create it if not
$testdir = "testdir"
if (! (Test-Path -Path "$testdir" -PathType Container)) {
    New-Item -Path $testdir -ItemType Directory
}

#Spawn a random assortment of files and folders within the test directory
$numfolders = 1000
$foldersWithoutFiles = [System.Collections.Generic.List[string]]::new()

foreach ($i in 0..($numfolders - 1)) {
    $folder = New-Item -Path "$testdir\folder-$i" -ItemType Directory -Force -ErrorAction Stop
    
    #Give the folder a random age from 1 to 180 days ago
    $rand_age_days = Get-Random -Minimum 1 -Maximum 181
    $oldDate = (Get-Date).AddDays(-$rand_age_days)
    $folder.CreationTime = $oldDate
    $folder.LastWriteTime = $oldDate
    $folder.LastAccessTime = $oldDate

    #Generate test files in directory (abitrarily, if $i * $rand_age_days % 2 == 0)
    $magic_number = $i * $rand_age_days
    $CreateFiles = ($magic_number % 2 -eq 0)

    #If the test directory doesn't have files in it (this list has all folders that should get deleted prior to date check)
    if ((New-TestFiles -Directory $folder -CreateFiles $CreateFiles) -eq 0) {
        $foldersWithoutFiles.Add("$folder")
    }
}

#Check if prune is available and ready to run
$PrunePath = "prune.py"
$ConfigPath = "config.toml"
$VirtualEnvPath = ".venv"

if ((Test-Path -Path $PrunePath -PathType Leaf) -and (Test-Path -Path $ConfigPath -PathType Leaf)) {
    #Read the config file and convert to a PowerShell object
    $config = Get-Content -Path "$ConfigPath" -Raw | ConvertFrom-Toml

    #Filter foldersWithoutFiles for the selected threshold
    $threshold = $config.settings.threshold
    Write-Output "Threshold is $threshold days or newer."
    $foldersShouldRemove = $foldersWithoutFiles.Where({ ((Get-Date) - (Get-Item $_).LastWriteTime).Days -gt $threshold })
    
    #Check if config matches testing directory
    if ($config.settings.directory -ne $testdir) {
        $config.settings.directory = $testdir
        $config | ConvertTo-Toml | Set-Content "$ConfigPath"
    }

    if (! (Test-Path -Path "$VirtualEnvPath" -PathType Container)) {
        python -m venv .venv
    }

    #Activate the virtual environment
    .\.venv\Scripts\Activate.ps1

    #Install requirements
    python.exe -m pip install --upgrade pip
    pip install -r requirements.txt

    #Run prune on test directory
    python $PrunePath

    #Deactivate the venv
    deactivate
    Remove-Item -Path "$VirtualEnvPath" -Recurse -Force
}

#Check that the prune ran properly
$remainingFolders = Get-ChildItem -Path "$testdir" -Directory | Select-Object -ExpandProperty FullName

try {
    foreach ($path in $foldersShouldRemove) {
        if ($remainingFolders -contains $path) {
            throw "Folder that should've been removed still in test directory."
        }
    }
} finally {
    Write-Output "Running cleanup..."

    #Remove all remaining test files
    Remove-Item -Path "$testdir" -Recurse -Force
}
