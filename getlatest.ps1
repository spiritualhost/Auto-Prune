#Get the latest release from GitHub
$owner = "spiritualhost"
$repo = "Auto-Prune"
$outDir = "dist"

#Get the latest release's metadata
$apiUrl = "https://api.github.com/repos/$owner/$repo/releases/latest"
$release = Invoke-RestMethod -Uri $apiUrl -Headers @{ "User-Agent" = "Auto-Prune-Updater" }

#Find the most recent .exe
$exeAsset = $release.assets | Where-Object { $_.name -like "*.exe" } | Select-Object -First 1

#Download the exe and update the local version
if ($exeAsset) {
    $destination = Join-Path -Path $outDir -ChildPath $exeAsset.name
    Invoke-WebRequest -Uri $exeAsset.browser_download_url -OutFile $destination
    Write-Output "Updated Auto-Prune to latest published release."
} else {
    Write-Error "No exe asset found."
}