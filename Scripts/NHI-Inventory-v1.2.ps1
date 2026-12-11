#requires -Modules Microsoft.Graph.Authentication, Microsoft.Graph.Applications, Microsoft.Graph.Users

$ErrorActionPreference = "Stop"

Write-Host "`nStarting Entra ID NHI inventory..." -ForegroundColor Cyan

if (-not (Get-MgContext)) {
    Connect-MgGraph -Scopes @(
        "Application.Read.All",
        "Directory.Read.All"
    )
}

$GraphContext = Get-MgContext
$AuditorUPN = $GraphContext.Account

if ([string]::IsNullOrWhiteSpace($AuditorUPN)) {
    throw "Unable to identify the signed-in Microsoft Graph account."
}

$Auditor = Get-MgUser -UserId $AuditorUPN -Property `
    "DisplayName,UserPrincipalName" -ErrorAction Stop

$AuditorName = if ($Auditor.DisplayName) {
    $Auditor.DisplayName
}
else {
    $AuditorUPN
}

$AuditDate = Get-Date -Format "yyyy-MM-dd HH:mm:ss"
$AuditExecutionTime = Get-Date

Write-Host "Auditor: $AuditorName ($AuditorUPN)" -ForegroundColor Cyan
Write-Host "Audit date: $AuditDate" -ForegroundColor Cyan

function Get-NHICredentialRisk {
    param(
        [AllowNull()]
        [object]$ExpiryDate
    )

    $today = Get-Date
    $warningDate = $today.AddDays(30)

    if ($null -eq $ExpiryDate) {
        return "Review"
    }
    elseif ([datetime]$ExpiryDate -lt $today) {
        return "High"
    }
    elseif ([datetime]$ExpiryDate -le $warningDate) {
        return "Medium"
    }
    else {
        return "Low"
    }
}

$applications = Get-MgApplication -All -Property @(
    "id",
    "appId",
    "displayName",
    "passwordCredentials",
    "keyCredentials"
)

$servicePrincipals = Get-MgServicePrincipal -All -Property @(
    "id",
    "appId",
    "displayName",
    "passwordCredentials",
    "keyCredentials"
)

Write-Host "`nApplication registrations retrieved: $($applications.Count)" -ForegroundColor Green
Write-Host "Service principals retrieved: $($servicePrincipals.Count)" -ForegroundColor Green

$report = foreach ($app in $applications) {

    $appOwners = Get-MgApplicationOwner -ApplicationId $app.Id -All
    $ownerNames = ($appOwners | ForEach-Object { $_.AdditionalProperties["displayName"] } | Where-Object { $_ }) -join "; "
    $ownerUPNs = ($appOwners | ForEach-Object { $_.AdditionalProperties["userPrincipalName"] } | Where-Object { $_ }) -join "; "

    if (-not $ownerNames) { $ownerNames = "No owner assigned" }
    if (-not $ownerUPNs) { $ownerUPNs = "N/A" }

    $credentials = @()

    foreach ($credential in $app.PasswordCredentials) {
        $credentials += [PSCustomObject]@{
            Type        = "Client Secret"
            Name        = $credential.DisplayName
            StartDate   = $credential.StartDateTime
            ExpiryDate  = $credential.EndDateTime
            KeyId       = $credential.KeyId
        }
    }

    foreach ($credential in $app.KeyCredentials) {
        $credentials += [PSCustomObject]@{
            Type        = "Certificate"
            Name        = $credential.DisplayName
            StartDate   = $credential.StartDateTime
            ExpiryDate  = $credential.EndDateTime
            KeyId       = $credential.KeyId
        }
    }

    if ($credentials.Count -eq 0) {
        [PSCustomObject]@{
            AuditDate           = $AuditDate
            AuditorName         = $AuditorName
            AuditorUPN          = $AuditorUPN
            IdentityType        = "Application"
            Application         = $app.DisplayName
            AppId               = $app.AppId
            ApplicationOwner    = $ownerNames
            ApplicationOwnerUPN = $ownerUPNs
            CredentialType      = "None detected"
            CredentialName      = "N/A"
            CredentialKeyId     = $null
            StartDate           = $null
            ExpiryDate          = $null
            DaysUntilExpiry     = $null
            Risk                = "Review"
            AuditFinding        = "No client secret or certificate detected in app registration metadata. Review the application's authentication method."
        }

        continue
    }

    foreach ($credential in $credentials) {

        $expiry = $null
        $daysRemaining = $null

        if ($null -ne $credential.ExpiryDate) {
            $expiry = [datetime]$credential.ExpiryDate
            $daysRemaining = [math]::Ceiling(
                ($expiry - $AuditExecutionTime).TotalDays
            )
        }

        $risk = Get-NHICredentialRisk -ExpiryDate $expiry

        $finding = switch ($risk) {
            "High"   { "Credential has expired. Investigate and remediate through the approved process." }
            "Medium" { "Credential expires within 30 days. Review ownership and plan rotation." }
            "Low"    { "Credential is not due to expire within the next 30 days. Continue monitoring." }
            default  { "Credential expiry metadata requires review." }
        }

        [PSCustomObject]@{
            AuditDate           = $AuditDate
            AuditorName         = $AuditorName
            AuditorUPN          = $AuditorUPN
            IdentityType        = "Application"
            Application         = $app.DisplayName
            AppId               = $app.AppId
            ApplicationOwner    = $ownerNames
            ApplicationOwnerUPN = $ownerUPNs
            CredentialType      = $credential.Type
            CredentialName      = $credential.Name
            CredentialKeyId     = $credential.KeyId
            StartDate           = $credential.StartDate
            ExpiryDate          = $expiry
            DaysUntilExpiry     = $daysRemaining
            Risk                = $risk
            AuditFinding        = $finding
        }
    }
}

$servicePrincipalReport = foreach ($sp in $servicePrincipals) {

    $credentials = @()

    foreach ($credential in $sp.PasswordCredentials) {
        $credentials += [PSCustomObject]@{
            Type        = "Client Secret"
            Name        = $credential.DisplayName
            StartDate   = $credential.StartDateTime
            ExpiryDate  = $credential.EndDateTime
            KeyId       = $credential.KeyId
        }
    }

    foreach ($credential in $sp.KeyCredentials) {
        $credentials += [PSCustomObject]@{
            Type        = "Certificate"
            Name        = $credential.DisplayName
            StartDate   = $credential.StartDateTime
            ExpiryDate  = $credential.EndDateTime
            KeyId       = $credential.KeyId
        }
    }

    if ($credentials.Count -eq 0) {
        [PSCustomObject]@{
            AuditDate           = $AuditDate
            AuditorName         = $AuditorName
            AuditorUPN          = $AuditorUPN
            IdentityType        = "Service Principal"
            Application         = $sp.DisplayName
            AppId               = $sp.AppId
            ApplicationOwner    = "N/A"
            ApplicationOwnerUPN = "N/A"
            CredentialType      = "None detected"
            CredentialName      = "N/A"
            CredentialKeyId     = $null
            StartDate           = $null
            ExpiryDate          = $null
            DaysUntilExpiry     = $null
            Risk                = "Review"
            AuditFinding        = "No client secret or certificate detected in service-principal metadata. Review the identity's authentication method."
        }

        continue
    }

    foreach ($credential in $credentials) {

        $expiry = $null
        $daysRemaining = $null

        if ($null -ne $credential.ExpiryDate) {
            $expiry = [datetime]$credential.ExpiryDate
            $daysRemaining = [math]::Ceiling(
                ($expiry - $AuditExecutionTime).TotalDays
            )
        }

        $risk = Get-NHICredentialRisk -ExpiryDate $expiry

        $finding = switch ($risk) {
            "High"   { "Credential has expired. Investigate and remediate through the approved process." }
            "Medium" { "Credential expires within 30 days. Review ownership and plan rotation." }
            "Low"    { "Credential is not due to expire within the next 30 days. Continue monitoring." }
            default  { "Credential expiry metadata requires review." }
        }

        [PSCustomObject]@{
            AuditDate           = $AuditDate
            AuditorName         = $AuditorName
            AuditorUPN          = $AuditorUPN
            IdentityType        = "Service Principal"
            Application         = $sp.DisplayName
            AppId               = $sp.AppId
            ApplicationOwner    = "N/A"
            ApplicationOwnerUPN = "N/A"
            CredentialType      = $credential.Type
            CredentialName      = $credential.Name
            CredentialKeyId     = $credential.KeyId
            StartDate           = $credential.StartDate
            ExpiryDate          = $expiry
            DaysUntilExpiry     = $daysRemaining
            Risk                = $risk
            AuditFinding        = $finding
        }
    }
}

$report += $servicePrincipalReport

Write-Host "`nInventory completed." -ForegroundColor Green
Write-Host "Application registrations assessed: $($applications.Count)"
Write-Host "Service principals assessed: $($servicePrincipals.Count)"
Write-Host "Inventory records: $(@($report).Count)"

$report |
    Sort-Object Risk, Application |
    Format-Table IdentityType, Application, CredentialType, ExpiryDate,
        DaysUntilExpiry, Risk -AutoSize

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
