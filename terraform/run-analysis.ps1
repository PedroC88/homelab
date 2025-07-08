# PowerShell script to run Proxmox infrastructure analysis
# Usage: .\run-analysis.ps1 -ProxmoxHost "192.168.4.30" -ProxmoxUser "root" -OutputDir ".\generated"

param(
    [Parameter(Mandatory=$true)]
    [string]$ProxmoxHost,

    [Parameter(Mandatory=$true)]
    [string]$ProxmoxUser,

    [Parameter(Mandatory=$false)]
    [string]$OutputDir = ".\generated-$(Get-Date -Format 'yyyyMMdd-HHmmss')"
)

Write-Host "Proxmox Infrastructure Analysis" -ForegroundColor Green
Write-Host "===============================" -ForegroundColor Green
Write-Host "Host: $ProxmoxHost"
Write-Host "User: $ProxmoxUser"
Write-Host "Output: $OutputDir"
Write-Host ""

# Check if Python is available
try {
    $pythonVersion = python3 --version 2>&1
    Write-Host "Python version: $pythonVersion" -ForegroundColor Green
} catch {
    Write-Host "Error: Python 3 is not installed or not in PATH" -ForegroundColor Red
    Write-Host "Please install Python 3 and try again" -ForegroundColor Red
    exit 1
}

# Check if SSH is available
try {
    ssh -V 2>&1 | Out-Null
    Write-Host "SSH is available" -ForegroundColor Green
} catch {
    Write-Host "Error: SSH is not installed or not in PATH" -ForegroundColor Red
    Write-Host "Please install OpenSSH and try again" -ForegroundColor Red
    exit 1
}

# Test SSH connection
Write-Host "Testing SSH connection to $ProxmoxHost..." -ForegroundColor Yellow
try {
    $testResult = ssh -o ConnectTimeout=5 -o StrictHostKeyChecking=no "$ProxmoxUser@$ProxmoxHost" "echo 'Connection successful'"
    if ($testResult -eq "Connection successful") {
        Write-Host "SSH connection successful" -ForegroundColor Green
    } else {
        Write-Host "SSH connection failed" -ForegroundColor Red
        exit 1
    }
} catch {
    Write-Host "SSH connection failed: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}

# Run the analysis
Write-Host "Starting Proxmox infrastructure analysis..." -ForegroundColor Yellow
try {
    python3 .\analyze-proxmox-standalone.py $ProxmoxHost $ProxmoxUser $OutputDir

    if ($LASTEXITCODE -eq 0) {
        Write-Host ""
        Write-Host "Analysis completed successfully!" -ForegroundColor Green
        Write-Host "Files generated in: $OutputDir" -ForegroundColor Green

        # List generated files
        Write-Host ""
        Write-Host "Generated files:" -ForegroundColor Cyan
        Get-ChildItem -Path $OutputDir -File | ForEach-Object {
            Write-Host "  $($_.Name)" -ForegroundColor White
        }

        Write-Host ""
        Write-Host "Next steps:" -ForegroundColor Yellow
        Write-Host "1. Review the generated files in $OutputDir" -ForegroundColor White
        Write-Host "2. Copy terraform.tfvars.example to terraform.tfvars" -ForegroundColor White
        Write-Host "3. Update terraform.tfvars with your API credentials" -ForegroundColor White
        Write-Host "4. Run 'terraform init' and 'terraform plan'" -ForegroundColor White
    } else {
        Write-Host "Analysis failed with exit code: $LASTEXITCODE" -ForegroundColor Red
        exit 1
    }
} catch {
    Write-Host "Error running analysis: $($_.Exception.Message)" -ForegroundColor Red
    exit 1
}
