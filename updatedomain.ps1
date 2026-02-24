
[CmdletBinding(SupportsShouldProcess = $true, ConfirmImpact = 'High')]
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

    if (-not $User.UserPrincipalName) { continue }

    $UPN = $User.UserPrincipalName

    # Skip users already on new domain
    if ($UPN -like "*@$NewDomain") { continue }

    # Only process users from old domains
    if (-not ($OldDomains | Where-Object { $UPN -like "*@$_" })) {
        continue
    }

    $Sam = $User.SamAccountName
    $LocalPart = $UPN.Split("@")[0]

    $NewUPN = "$LocalPart@$NewDomain"
    $NewPrimarySMTP = "SMTP:$LocalPart@$NewDomain"

    # ===== BUILD CLEAN PROXY ADDRESS LIST =====
    $Proxy = @()

    if ($User.proxyAddresses) {
        $Proxy = $User.proxyAddresses | Sort-Object -Unique
    }

    # Demote any existing primary SMTP
    $Proxy = $Proxy | ForEach-Object {
        if ($_ -cmatch '^SMTP:') {
            $_.Replace('SMTP:', 'smtp:')
        } else {
            $_
        }
    }

    # Remove any old instance of the new address
    $Proxy = $Proxy | Where-Object {
        $_ -notmatch "^smtp:$LocalPart@" -and $_ -notmatch "^SMTP:$LocalPart@"
    }

    # Add new primary SMTP
    $Proxy += $NewPrimarySMTP

    # Ensure final unique list
    $Proxy = $Proxy | Sort-Object -Unique

    # ===== BUILD PARAMS FOR SET-ADUSER =====
    $SetParams = @{
        UserPrincipalName = $NewUPN
        Replace           = @{ proxyAddresses = $Proxy }
    }

    # Only update mail attribute if it originally existed
    if ($User.mail) {
        $SetParams.Replace.mail = "$LocalPart@$NewDomain"
    }

    $Action = "UPN → $NewUPN; Primary SMTP → $LocalPart@$NewDomain"

    if ($PSCmdlet.ShouldProcess($Sam, $Action)) {
        Set-ADUser $User @SetParams
        Write-Host "Updated $Sam → $NewUPN"
    }
}
