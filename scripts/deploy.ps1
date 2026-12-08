# Guarded deploy of one or more paths inside a single customer folder.
#
# Usage: .\scripts\deploy.ps1 customers\sandbox-rudra-motors
#        .\scripts\deploy.ps1 customers\sandbox-rudra-motors\main\default\classes\RM_Foo.cls

param(
    [Parameter(Mandatory = $true, ValueFromRemainingArguments = $true)][string[]]$Paths
)

. (Join-Path $PSScriptRoot 'org-guard.ps1')

try {
    $customer = Get-CustomerForPaths $Paths
}
catch {
    Write-Host $_.Exception.Message -ForegroundColor Red
    exit 1
}
$org = Confirm-CustomerOrg $customer 'DEPLOY' $Paths

# The user confirmed above, so pass --yes. deploy.mjs syncs with origin/main, takes the
# customer's deploy lock, deploys, and commits + pushes the deployed paths on success.
# Paths only. For extra sf flags (tests, --dry-run) call it directly:
#   node scripts/sync/deploy.mjs customers/x/.../Foo.cls -- --test-level RunSpecifiedTests --tests FooTest
$null = $org
& node (Join-Path $PSScriptRoot 'sync/deploy.mjs') @Paths --yes
exit $LASTEXITCODE
