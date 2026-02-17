[CmdletBinding(SupportsShouldProcess=$true, ConfirmImpact='High')]
param()

Import-Module ActiveDirectory

# ===== HARD-CODED DOMAINS =====
$NewDomain  = "brightoncitymi.gov"

$OldDomains = @(
    "brightoncitypolice.org",
    "brightoncity.org"
)

$Users = Get-ADUser -Filter * `
    -Properties SamAccountName, UserPrincipalName, proxyAddresses, mail

foreach ($User in $Users) {

    # Skip users without a UPN
    if (-not $User.UserPrincipalName) { continue }

    $UPN = $User.UserPrincipalName

    # Skip users already on the new domain
    if ($UPN -like "*@$NewDomain") { continue }

    # Only process users on old domains
    if (-not ($OldDomains | Where-Object { $UPN -like "*@$_" })) {
        continue
    }

    $SamAccountName = $User.SamAccountName
    $LocalPart      = $UPN.Split("@")[0]

    $NewUPN         = "$LocalPart@$NewDomain"
    $NewPrimarySMTP = "SMTP:$LocalPart@$NewDomain"

    # Ensure proxyAddresses is treated as an array
    $ProxyAddresses = @()
    if ($User.proxyAddresses) {
        $ProxyAddresses = @($User.proxyAddresses)
    }

    # Demote existing primary SMTP
    $ProxyAddresses = $ProxyAddresses | ForEach-Object {
        if ($_ -cmatch "^SMTP:") {
            $_ -replace "^SMTP:", "smtp:"
        }
        else {
            $_
        }
    }

    # Add new primary SMTP if missing
    if ($ProxyAddresses -notcontains $NewPrimarySMTP) {
        $ProxyAddresses += $NewPrimarySMTP
    }

    $SetParams = @{
        UserPrincipalName = $NewUPN
        Replace           = @{ proxyAddresses = $ProxyAddresses }
    }

    if ($User.mail) {
        $SetParams.EmailAddress = "$LocalPart@$NewDomain"
    }

    $Action = "Change UPN: $UPN -> $NewUPN; Set Primary SMTP: $LocalPart@$NewDomain; Update proxyAddresses"

    if ($PSCmdlet.ShouldProcess($SamAccountName, $Action)) {
        Set-ADUser $User @SetParams
        Write-Host "Updated $SamAccountName → $NewUPN"
    }
}
