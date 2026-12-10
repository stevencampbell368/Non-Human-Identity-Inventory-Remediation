# Microsoft Entra ID - NHI Inventory and Risk Assessment

$ErrorActionPreference = "Stop"

Write-Host "`nStarting Entra ID application inventory..." -ForegroundColor Cyan

if (-not (Get-MgContext)) {
    Connect-MgGraph -Scopes "Application.Read.All", "Directory.Read.All"
}

$context = Get-MgContext
$AuditorUPN = $context.Account
$Auditor = Get-MgUser -UserId $AuditorUPN -Property "DisplayName,UserPrincipalName"
$AuditorName = $Auditor.DisplayName
$AuditDate = Get-Date -Format "yyyy-MM-dd HH:mm:ss"

Write-Host "Auditor: $AuditorName ($AuditorUPN)" -ForegroundColor Cyan
Write-Host "Audit date: $AuditDate" -ForegroundColor Cyan

function Get-NHICredentialRisk {
    param($ExpiryDate)

    $today = Get-Date

    if ($null -eq $ExpiryDate) {
        return "Review"
    }
    elseif ([datetime]$ExpiryDate -lt $today) {
        return "High"
    }
    elseif ([datetime]$ExpiryDate -le $today.AddDays(30)) {
        return "Medium"
    }
    else {
        return "Low"
    }
}

$applications = Get-MgApplication -All -Property "id,appId,displayName,passwordCredentials,keyCredentials"

Write-Host "`nApplications retrieved: $($applications.Count)" -ForegroundColor Green

$report = foreach ($app in $applications) {

    $credentials = @()

    foreach ($credential in $app.PasswordCredentials) {
        $credentials += [PSCustomObject]@{
            Type       = "Client Secret"
            Name       = $credential.DisplayName
            StartDate  = $credential.StartDateTime
            ExpiryDate = $credential.EndDateTime
            KeyId      = $credential.KeyId
        }
    }

    foreach ($credential in $app.KeyCredentials) {
        $credentials += [PSCustomObject]@{
            Type       = "Certificate"
            Name       = $credential.DisplayName
            StartDate  = $credential.StartDateTime
            ExpiryDate = $credential.EndDateTime
            KeyId      = $credential.KeyId
        }
    }

    if ($credentials.Count -eq 0) {
        [PSCustomObject]@{
            AuditDate       = $AuditDate
            AuditorName     = $AuditorName
            AuditorUPN      = $AuditorUPN
            Application     = $app.DisplayName
            AppId           = $app.AppId
            CredentialType  = "None detected"
            CredentialName  = "N/A"
            CredentialKeyId = $null
            StartDate       = $null
            ExpiryDate      = $null
            DaysUntilExpiry = $null
            Risk            = "Review"
        }

        continue
    }

    foreach ($credential in $credentials) {

        $expiry = $credential.ExpiryDate
        $daysRemaining = $null

        if ($expiry) {
            $daysRemaining = [math]::Ceiling(([datetime]$expiry - (Get-Date)).TotalDays)
        }

        $risk = Get-NHICredentialRisk -ExpiryDate $expiry

        [PSCustomObject]@{
            AuditDate       = $AuditDate
            AuditorName     = $AuditorName
            AuditorUPN      = $AuditorUPN
            Application     = $app.DisplayName
            AppId           = $app.AppId
            CredentialType  = $credential.Type
            CredentialName  = $credential.Name
            CredentialKeyId = $credential.KeyId
            StartDate       = $credential.StartDate
            ExpiryDate      = $expiry
            DaysUntilExpiry = $daysRemaining
            Risk            = $risk
        }
    }
}

Write-Host "`nInventory completed." -ForegroundColor Green
Write-Host "Applications assessed: $($applications.Count)"
Write-Host "Inventory records: $(@($report).Count)"

$report |
    Sort-Object Risk, Application |
    Format-Table Application, CredentialType, ExpiryDate, DaysUntilExpiry, Risk -AutoSize

$highCount = @($report | Where-Object { $_.Risk -eq "High" }).Count
$mediumCount = @($report | Where-Object { $_.Risk -eq "Medium" }).Count
$lowCount = @($report | Where-Object { $_.Risk -eq "Low" }).Count
$reviewCount = @($report | Where-Object { $_.Risk -eq "Review" }).Count

Write-Host "`nRisk summary:" -ForegroundColor Cyan
Write-Host "High: $highCount | Medium: $mediumCount | Low: $lowCount | Review: $reviewCount"

$outputDirectory = Join-Path $PSScriptRoot "Reports"

if (-not (Test-Path $outputDirectory)) {
    New-Item -Path $outputDirectory -ItemType Directory | Out-Null
}

$timestamp = Get-Date -Format "yyyyMMdd_HHmmss"
$reportPath = Join-Path $outputDirectory "NHI_Inventory_$timestamp.csv"

$report | Export-Csv -Path $reportPath -NoTypeInformation -Encoding utf8

Write-Host "`nCSV report successfully exported:" -ForegroundColor Green
Write-Host $reportPath -ForegroundColor Cyan
