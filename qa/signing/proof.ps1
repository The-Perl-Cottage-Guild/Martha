$ErrorActionPreference = 'Stop'
$qa = $PSScriptRoot
$work = Join-Path $env:RUNNER_TEMP 'Martha Signing Proof'
New-Item -ItemType Directory $work | Out-Null
$sdk = Get-ChildItem "${env:ProgramFiles(x86)}\Windows Kits\10\bin\*\x64\signtool.exe" |
    Sort-Object { [version]$_.Directory.Parent.Name } -Descending | Select-Object -First 1
if (!$sdk) { throw 'Windows SDK SignTool is missing' }
$iscc = "${env:ProgramFiles(x86)}\Inno Setup 6\ISCC.exe"
if (!(Test-Path $iscc)) {
    $innoDownload = Join-Path $work 'innosetup-6.7.4.exe'
    curl.exe --fail --location --max-time 90 -o $innoDownload https://github.com/jrsoftware/issrc/releases/download/is-6_7_4/innosetup-6.7.4.exe
    if ($LASTEXITCODE -or (Get-FileHash $innoDownload).Hash -ne 'A549929319F9120716677C685535CA4671E4B937B5FDC87E2585F32D8EB30E8C') { throw 'Inno Setup download failed integrity check' }
    $process = Start-Process $innoDownload -ArgumentList '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART' -Wait -PassThru
    if ($process.ExitCode -or !(Test-Path $iscc)) { throw 'Inno Setup installation failed' }
}
$certificate = New-SelfSignedCertificate -Type CodeSigningCert -Subject 'CN=Martha CI Test Publisher' -CertStoreLocation Cert:\CurrentUser\My
$certFile = Join-Path $work 'TestPublisher.cer'
Export-Certificate -Cert $certificate -FilePath $certFile | Out-Null
Import-Certificate -FilePath $certFile -CertStoreLocation Cert:\LocalMachine\Root | Out-Null
Write-Host "::notice::Test certificate installed in the disposable runner trust store."
$thumbprint = $certificate.Thumbprint
$timestamp = 'http://timestamp.digicert.com'
function Confirm-Signature($exe) {
    & $sdk.FullName verify /pa /all /tw /v $exe
    if ($LASTEXITCODE -ne 0) { throw "SignTool verify failed for $exe" }
    $signature = Get-AuthenticodeSignature -LiteralPath $exe
    if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Thumbprint -ne $thumbprint -or !$signature.TimeStamperCertificate) {
        throw "Expected a valid timestamped Martha test signature: $exe"
    }
    $hash = (Get-FileHash -LiteralPath $exe -Algorithm SHA256).Hash
    Write-Host "::notice::Verified timestamp and test publisher in $exe (SHA-256 $hash)"
}
function Test-Example($exe) {
    $env:PAR_GLOBAL_TMPDIR = Join-Path $work ([guid]::NewGuid().ToString('N'))
    New-Item -ItemType Directory $env:PAR_GLOBAL_TMPDIR | Out-Null
    python "$qa\click.py" $exe
    if ($LASTEXITCODE) { throw "Example window or click failed: $exe" }
    Write-Host "::notice::Button click passed in $exe"
}
$unsigned = Join-Path $work 'Unsigned Example.exe'
$example = Join-Path $work 'Example.exe'
Copy-Item -LiteralPath "$qa\example.exe" $unsigned
$unsignedHash = (Get-FileHash $unsigned).Hash
Test-Example $unsigned
$helper = Join-Path $qa '..\..\packaging\windows\Sign-Application.ps1'
$receipt = & $helper -Application $unsigned -SignedCopy $example -SignTool $sdk.FullName -CertificateThumbprint $thumbprint -TimestampServer $timestamp | ConvertFrom-Json
Confirm-Signature $example
$signedHash = (Get-FileHash $example).Hash
if ($signedHash -ne $receipt.sha256 -or $receipt.publisherThumbprint -ne $thumbprint -or !$receipt.timestampAuthority) { throw 'Signed artifact does not match its receipt' }
if ($signedHash -eq $unsignedHash -or (Get-FileHash $unsigned).Hash -ne $unsignedHash) { throw 'The original or signed application has unexpected contents' }
try {
    & $helper -Application $unsigned -SignedCopy $example -SignTool $sdk.FullName -CertificateThumbprint $thumbprint -TimestampServer $timestamp
    throw 'The helper accepted an existing output name'
} catch {
    if ($_.Exception.Message -notlike 'Signed copy already exists:*') { throw }
}
Test-Example $example
Copy-Item -LiteralPath "$qa\proof.iss" $work
# Inno substitutes $q with a quote and $f with the path of each signable file.
$command = '/Sproof=$q' + $sdk.FullName + '$q sign /sha1 ' + $thumbprint + ' /fd SHA256 /td SHA256 /tr ' + $timestamp + ' $f'
& $iscc $command (Join-Path $work 'proof.iss')
if ($LASTEXITCODE) { throw 'Signed installer compilation failed' }
$setup = Join-Path $work 'Proof-Setup.exe'
Confirm-Signature $setup
$install = Join-Path $work 'Installed Example'
$process = Start-Process -FilePath $setup -ArgumentList ('/VERYSILENT /SUPPRESSMSGBOXES /NORESTART /DIR="' + $install + '"') -Wait -PassThru
if ($process.ExitCode -ne 0) { throw "Installer exited $($process.ExitCode)" }
$installed = Join-Path $install 'Example.exe'
Confirm-Signature $installed
if ((Get-FileHash $installed).Hash -ne $signedHash) { throw 'Installer changed the signed application' }
Test-Example $installed
$uninstaller = Join-Path $install 'unins000.exe'
Confirm-Signature $uninstaller
$process = Start-Process -FilePath $uninstaller -ArgumentList '/VERYSILENT /SUPPRESSMSGBOXES /NORESTART' -Wait -PassThru
if ($process.ExitCode -ne 0 -or (Test-Path $installed)) { throw 'Uninstaller did not remove the example' }
Write-Output 'PASS: signed packed application, installed application, Inno Setup and uninstaller'
