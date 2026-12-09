[CmdletBinding()]
param(
    [Parameter(Mandatory)][string]$Application,
    [Parameter(Mandatory)][string]$SignedCopy,
    [Parameter(Mandatory)][string]$SignTool,
    [Parameter(Mandatory)][ValidatePattern('^[0-9a-fA-F]{40}$')][string]$CertificateThumbprint,
    [Parameter(Mandatory)][uri]$TimestampServer
)

$ErrorActionPreference = 'Stop'
if ($TimestampServer.Scheme -notin @('https', 'http')) { throw 'Use an HTTP or HTTPS RFC 3161 timestamp service.' }
$source = Get-Item -LiteralPath $Application
$tool = (Get-Item -LiteralPath $SignTool).FullName
$target = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($SignedCopy)
if ($source.Extension -ne '.exe' -or [IO.Path]::GetExtension($target) -ne '.exe') {
    throw 'Choose an application EXE and a destination ending in .exe.'
}
if (Test-Path -LiteralPath $target) { throw "Signed copy already exists: $target" }
$cert = Get-Item -LiteralPath "Cert:\CurrentUser\My\$CertificateThumbprint"
if (!$cert.HasPrivateKey) { throw "The Windows certificate has no accessible signing key: $CertificateThumbprint" }
$existing = Get-AuthenticodeSignature -LiteralPath $source.FullName
if ($existing.Status -ne 'NotSigned') { throw "Start with an unsigned application EXE. Windows reported $($existing.Status)." }
$folder = Split-Path -Parent $target
$staged = Join-Path $folder ('.martha-sign-' + [guid]::NewGuid().ToString('N') + '.exe')
try {
    Copy-Item -LiteralPath $source.FullName -Destination $staged
    & $tool sign /sha1 $cert.Thumbprint /fd SHA256 /tr $TimestampServer.AbsoluteUri /td SHA256 $staged | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "SignTool signing failed (exit $LASTEXITCODE)." }
    & $tool verify /pa /all /tw /v $staged | Out-Host
    if ($LASTEXITCODE -ne 0) { throw "SignTool verification failed (exit $LASTEXITCODE)." }
    $signature = Get-AuthenticodeSignature -LiteralPath $staged
    if ($signature.Status -ne 'Valid' -or $signature.SignerCertificate.Thumbprint -ne $cert.Thumbprint -or !$signature.TimeStamperCertificate) {
        throw 'Expected a valid Authenticode signature with the selected publisher and a timestamp.'
    }
    $hash = (Get-FileHash -LiteralPath $staged -Algorithm SHA256).Hash
    [IO.File]::Move($staged, $target)
    [ordered]@{
        file = $target
        sha256 = $hash
        publisher = $signature.SignerCertificate.Subject
        publisherThumbprint = $signature.SignerCertificate.Thumbprint
        timestampAuthority = $signature.TimeStamperCertificate.Subject
    } | ConvertTo-Json
} finally {
    if (Test-Path -LiteralPath $staged) { Remove-Item -LiteralPath $staged }
}
