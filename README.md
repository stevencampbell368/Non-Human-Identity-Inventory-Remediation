# Microsoft Entra ID – Non-Human Identity Inventory & Credential Review

**IAM Portfolio Project | Microsoft Entra ID | PowerShell | Microsoft Graph**

## Project Overview

This project explores how to build a basic inventory of non-human identities in Microsoft Entra ID and review the client secrets and certificates associated with them.

The PowerShell script checks both application registrations and service principals, highlights credentials that are expired or nearing expiry, and exports the results to a CSV report.

The current version is **read-only**. It helps identify items that may need attention; it does not rotate credentials, disable identities or make changes in Entra ID. Automated remediation is a possible future phase.

### Project Goals

- Build an inventory of application registrations and service principals.
- Review client-secret and certificate expiry dates.
- Highlight credentials that are expired or approaching expiry.
- Flag identities where no client secret or certificate is detected for further review.
- Include application owner details where available.
- Record when the audit was run and which account ran it.
- Export the results into a CSV report.

## Architecture

The diagram shows the main steps: connect to Microsoft Entra ID, collect identity and credential details, review expiry dates, and export the results.

![Non-Human Identity Inventory Architecture](Diagrams/architecture.png)

- [View the editable architecture diagram](Diagrams/entra-nhi-inventory-architecture.drawio)

## Technologies Used

| Technology | Purpose |
|---|---|
| Microsoft Entra ID | Identity directory and application management |
| PowerShell 7 | Runs the inventory script |
| Microsoft Graph | Retrieves identity and credential information |
| Visual Studio Code | Script development |
| Microsoft Excel | Reviews the exported report |
| GitHub | Stores the project, documentation and evidence |

## Lab Environment

The project was built in a dedicated Microsoft Entra ID test tenant using an Entra ID P2 trial.

Four test application registrations were created to check different credential scenarios:

| Test application | Scenario | Expected result |
|---|---|---|
| `NHI-LAB-Healthy-App` | Client secret with a healthy expiry date | Low |
| `NHI-LAB-Expiring-App` | Client secret approaching expiry | Medium |
| `NHI-LAB-Expired-App` | No client secret or certificate configured | Review |
| `NHI-LAB-Certificate-App` | Certificate configured | Low |

**Note:** The third test application retains the name `NHI-LAB-Expired-App` from the original lab setup. It does not contain an expired credential; it has no client secret or certificate configured, so the script marks it as `Review`.

Owners were assigned to the test application registrations. The script collects owner details for application registrations, but does not currently check service-principal owners.

## How the Script Works

**Script:** [`NHI-Inventory-v1.2.ps1`](Scripts/NHI-Inventory-v1.2.ps1)

The script:

1. Connects to Microsoft Graph if a suitable session is not already active.
2. Records the signed-in auditor and audit date.
3. Retrieves application registrations and service principals.
4. Checks their client-secret and certificate details.
5. Retrieves owner information for application registrations.
6. Highlights credentials based on their expiry dates.
7. Combines the findings into one report and exports a CSV file.

### Microsoft Graph Access

The script uses these Microsoft Graph permissions:

- `Application.Read.All` – reads application registrations, service principals and their credential details.
- `Directory.Read.All` – supports directory lookups, including resolving the auditor and application owner details.

These are read permissions. The script does not request permission to change identities or credentials.

### Running the Script

The script requires these Microsoft Graph PowerShell modules:

- `Microsoft.Graph.Authentication`
- `Microsoft.Graph.Applications`
- `Microsoft.Graph.Users`

Install the required modules:

```powershell
Install-Module Microsoft.Graph.Authentication -Scope CurrentUser
Install-Module Microsoft.Graph.Applications -Scope CurrentUser
Install-Module Microsoft.Graph.Users -Scope CurrentUser
```

Connect to Microsoft Graph:

```powershell
Connect-MgGraph -Scopes @(
    "Application.Read.All",
    "Directory.Read.All"
)
```

Run the script from the `Scripts` folder:

```powershell
./NHI-Inventory-v1.2.ps1
```

The script saves each run to a `Reports` folder inside `Scripts`, using a timestamped filename. The example report included in this repository has been placed in the top-level `Reports` folder for easier access.

## Credential Review

The script uses four simple indicators:

| Result | What it means |
|---|---|
| High | The credential expiry date has passed |
| Medium | The credential expires within 30 days |
| Low | The credential expires in more than 30 days |
| Review | No client secret or certificate was detected, or an expiry date was unavailable |

These indicators focus on credential expiry. They are not a complete security rating for an identity.

A `None detected` result means the script did not find a client secret or certificate in the details it checks. It does not mean the identity has no way to authenticate. Other methods, such as federated credentials and managed identities, are not covered by this version.


## Business Impact of Expired Application Credentials

Application credentials are used by applications and services to authenticate to Microsoft Entra ID and other resources. When an application depends on a client secret or certificate that expires, authentication requests using that credential can fail.

The operational impact depends on how the application uses the credential. For example, if an HR platform relies on an expired client secret for an SSO integration or another authentication flow, users may be unable to sign in to that application. This can disrupt access to business services such as HR and payroll.

Credential expiry should therefore be treated as a potential service-availability risk, not only as an administrative task. Maintaining an inventory of application credentials, recording application ownership and monitoring expiry dates can help teams identify risks early and coordinate renewal before disruption occurs.

**Important:** An expired client secret does not automatically mean that every user will be unable to access an application. The impact depends on the application's authentication design and whether it relies on the expired credential.

## Microsoft Entra Recommendations

Microsoft Entra provides the **Renew expiring application credentials** recommendation to help administrators identify applications with credentials approaching expiry. The recommendation is shown with a priority and provides an impacted-resources view to help administrators identify applications that require attention.

### Recommendations Overview

The overview below shows the recommendation in the Microsoft Entra recommendations list, including its High priority.

![Microsoft Entra Recommendations Overview](Screenshots/NHI-Entra-Recommendations-Overview.png)

### Impacted Application

The impacted-resources view identifies the application associated with the recommendation, along with its first-detected date and current recommendation status. The application ID has been redacted from the screenshot.

![Microsoft Entra Impacted Application](Screenshots/NHI-Entra-Impacted-Application-ID-Redacted.png)

### Operational Response

When an application is listed:

1. Identify the application owner and confirm the application's business purpose.
2. Review the credential type and expiry date in the application registration.
3. Confirm which services or integrations depend on the credential.
4. Coordinate credential renewal with the application owner before expiry.
5. Validate that the application can authenticate successfully after the change.
6. Confirm that dependent services continue to operate before retiring the previous credential, where applicable.

**Scope note:** These screenshots demonstrate Microsoft's recommendation for credentials approaching expiry. They do not show an already-expired credential. The PowerShell inventory in this project separately checks credential expiry dates and classifies credentials whose expiry date has passed as `High`.

## Audit Results

The latest captured v1.2 run on **11 December 2026** produced the following results:

| Measure | Result |
|---|---:|
| Application registrations | 4 |
| Service principals | 97 |
| Inventory records | 101 |
| High | 0 |
| Medium | 1 |
| Low | 2 |
| Review | 98 |

**How to read the totals:** The script creates one row for each credential it finds. If an identity has no client secret or certificate, it creates one review row for that identity. An identity with multiple credentials can therefore produce multiple rows, so the number of report rows can be higher than the number of identities.

### Understanding the Review results

Most of the `Review` entries in this test run are service principals where no tenant-side client secret or certificate was detected. This includes Microsoft first-party service principals, which commonly use other authentication arrangements. The four service principals associated with the lab applications are also listed separately from their application-registration objects.

These entries are review prompts, not confirmed security issues. The current script does not identify first-party service principals separately or determine every authentication method they use. That is an area for improvement.

### Example Report

[View the sanitised sample inventory CSV](Reports/NHI_Inventory_20261210_200017.csv)

The linked sample report is from **10 December 2026**. The totals above are from the later v1.2 execution on **11 December 2026**. The report is included as an example of the exported format.

The report includes the audit date, auditor attribution, identity type, application name, AppId, application owner details where available, credential type, credential dates, days until expiry, risk result and finding.

The audit date is recorded using the local time of the computer running the script.

## Screenshots and Evidence

The screenshots show the test setup, credential examples and successful v1.2 run.

### 1. Microsoft Graph Connection

![Microsoft Graph Connection](Screenshots/NHI-Microsoft-Graph-Connection.png)

### 2. Application Registrations

![Application Registrations Inventory](Screenshots/NHI-App-Registrations-Inventory.webp)

### 3. NHI-LAB-Expired-App Registration

This screenshot shows the test application registration used in the lab. Despite its name, the app has no client secret or certificate configured; it is therefore classified as `Review`, not as an expired-credential finding.

![NHI-LAB-Expired-App Registration](Screenshots/NHI-LAB-Expired-App-Registered.png)

### 4. Healthy Application Overview

Application identifiers have been removed from this screenshot.

![Healthy Application Overview](Screenshots/NHI-Healthy-App-Overview.png)

### 5. Healthy Client Secret

![Healthy App Client Secret](Screenshots/NHI-Healthy-App-Client-Secret.png)

### 6. Expiring Client Secret

![Expiring Client Secret](Screenshots/NHI-Expiring-Secret.png)

### 7. Certificate Credential

![Certificate Credential](Screenshots/NHI-Certificate-Credential.png)

### 8. Expiry Risk Test

A separate test using sample dates to check the expired-credential result.

![Synthetic Expired Credential Test](Screenshots/NHI-Synthetic-Expired-Credential-Test.png)

### 9. Application Owner Assignments

![Application Owner Assignments](Screenshots/NHI-App-Owner-Assignments.png)

### 10. Successful v1.2 Execution

Shows the script retrieving both identity types and exporting the combined inventory.

![Successful NHI Inventory Execution](Screenshots/NHI-Successful-Execution.png)

### 11. Service Principal Inventory – Part 1

![Service Principal Inventory Part 1](Screenshots/NHI-Service-Principal-Inventory-Part-1.png)

### 12. Service Principal Inventory – Part 2

![Service Principal Inventory Part 2](Screenshots/NHI-Service-Principal-Inventory-Part-2.png)

### 13. CSV Export Confirmation

![CSV Export Confirmation](Screenshots/NHI-CSV-Export-Confirmation.png)

## Security Considerations

- The script collects credential details, not client-secret values or certificate private keys.
- Do not upload passwords, secrets, access tokens, private keys or PFX files to GitHub.
- Remove tenant IDs, application IDs, object IDs, email addresses and other identifying information from public evidence and reports.
- Use a test tenant and test identities when experimenting.
- The auditor details show which account ran the script; they are not a tamper-proof audit record.
- Review ownership and application dependencies before making any credential or identity changes.

## Limitations

The current version is an inventory and credential-expiry review tool. It does not yet:

- Identify first-party service principals separately from tenant-owned applications.
- Check service-principal owners.
- Review federated credentials or all other authentication methods.
- Discover and map managed identities to Azure resources.
- Review application permissions, directory roles or Azure role assignments.
- Check sign-in activity or identify unused identities.
- Automatically rotate credentials, remove credentials or disable identities.

### Future Development – Phase 2

Potential next steps include:

- Distinguish Microsoft first-party service principals from tenant-owned service principals, using the relevant directory information.
- Add service-principal owner checks.
- Expand the review to permissions and sign-in activity.
- Include managed identities and federated credentials.
- Add a controlled remediation process with approval and validation before changes are made.

## Key Learning Outcomes

Through this project, I gained practical experience in:

- Working with application registrations and service principals in Microsoft Entra ID.
- Using PowerShell and Microsoft Graph to collect identity information.
- Reviewing client-secret and certificate expiry dates.
- Creating a simple risk summary and exporting audit results.
- Checking application ownership.
- Documenting findings and recognising the limits of an automated inventory.

**Author:** Steven Campbell  
**Focus:** Identity and Access Management | Microsoft Entra ID | Non-Human Identity Governance | PowerShell
