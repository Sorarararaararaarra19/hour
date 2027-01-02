#Requires -Version 7.2
[CmdletBinding()]
param(
    [Parameter(Mandatory)][ValidateSet('CreateRequest', 'ImportCertificate', 'CopySecret')][string]$Action,
    [Parameter(Mandatory)][string]$PrivateDirectory,
    [string]$CertificatePath,
    [string]$ProfilePath,
    [ValidateSet('HOUR_CERTIFICATE_P12_BASE64', 'HOUR_P12_PASSWORD', 'HOUR_APPSTORE_PROFILE_BASE64',
                 'HOUR_WIDGET_APPSTORE_PROFILE_BASE64')][string]$SecretName
)
$ErrorActionPreference = 'Stop'
if (-not $IsWindows) { throw 'Use this helper on Windows with PowerShell 7.2 or later.' }
$privatePath = [IO.Path]::GetFullPath($PrivateDirectory)
# Keep signing material outside any Git checkout, including ignored locations.
$ancestor = $privatePath
while ($ancestor) {
    if (Test-Path -LiteralPath (Join-Path $ancestor '.git')) {
        throw 'PrivateDirectory must be outside every Git checkout.'
    }
    $parent = [IO.Directory]::GetParent($ancestor)
    $ancestor = if ($parent) { $parent.FullName } else { $null }
}
[IO.Directory]::CreateDirectory($privatePath) | Out-Null
$keyPath = Join-Path $privatePath 'distribution-key.dpapi'
$requestPath = Join-Path $privatePath 'hour-distribution.certSigningRequest'
$p12Path = Join-Path $privatePath 'AppleDistribution.p12'
$passwordPath = Join-Path $privatePath 'p12-password.dpapi'

function Write-NewFile([string]$Path, [byte[]]$Bytes) {
    $stream = [IO.File]::Open($Path, [IO.FileMode]::CreateNew, [IO.FileAccess]::Write)
    try { $stream.Write($Bytes, 0, $Bytes.Length) } finally { $stream.Dispose() }
}
function Protect-Local([byte[]]$Bytes) {
    return [Security.Cryptography.ProtectedData]::Protect($Bytes, $null, [Security.Cryptography.DataProtectionScope]::CurrentUser)
}
function Unprotect-Local([string]$Path) {
    return [Security.Cryptography.ProtectedData]::Unprotect([IO.File]::ReadAllBytes($Path), $null, [Security.Cryptography.DataProtectionScope]::CurrentUser)
}

# PowerShell cannot bind ReadOnlySpan<byte> on all supported versions.
# Keep that one .NET call in C# instead of requiring OpenSSL or a key store.
if (-not ('HourSigning.RsaKeyImport' -as [type])) {
    Add-Type -TypeDefinition @'
namespace HourSigning {
    public static class RsaKeyImport {
        public static System.Security.Cryptography.RSA Read(byte[] bytes) {
            var rsa = System.Security.Cryptography.RSA.Create();
            try {
                int read;
                rsa.ImportPkcs8PrivateKey(bytes, out read);
                if (read != bytes.Length) throw new System.ArgumentException("Trailing private-key data");
                return rsa;
            } catch { rsa.Dispose(); throw; }
        }
    }
}
'@
}

switch ($Action) {
    'CreateRequest' {
        if ((Test-Path -LiteralPath $keyPath) -or (Test-Path -LiteralPath $requestPath)) {
            if (-not ((Test-Path -LiteralPath $keyPath) -and (Test-Path -LiteralPath $requestPath))) {
                throw 'Incomplete existing signing files. They will not be overwritten; choose a new private directory.'
            }
            $request = [Security.Cryptography.X509Certificates.CertificateRequest]::LoadSigningRequestPem(
                [IO.File]::ReadAllText($requestPath), [Security.Cryptography.HashAlgorithmName]::SHA256,
                [Security.Cryptography.X509Certificates.CertificateRequestLoadOptions]::Default,
                [Security.Cryptography.RSASignaturePadding]::Pkcs1)
            Write-Output "Existing CSR retained and signature verified: $requestPath"
            return
        }
        $rsa = [Security.Cryptography.RSA]::Create(2048)
        $privateBytes = $null
        try {
            $request = [Security.Cryptography.X509Certificates.CertificateRequest]::new(
                'CN=hour Distribution', $rsa, [Security.Cryptography.HashAlgorithmName]::SHA256,
                [Security.Cryptography.RSASignaturePadding]::Pkcs1)
            $pem = $request.CreateSigningRequestPem()
            $verified = [Security.Cryptography.X509Certificates.CertificateRequest]::LoadSigningRequestPem(
                $pem, [Security.Cryptography.HashAlgorithmName]::SHA256,
                [Security.Cryptography.X509Certificates.CertificateRequestLoadOptions]::Default,
                [Security.Cryptography.RSASignaturePadding]::Pkcs1)
            if ([Convert]::ToBase64String($verified.PublicKey.EncodedKeyValue.RawData) -ne
                [Convert]::ToBase64String($request.PublicKey.EncodedKeyValue.RawData)) {
                throw 'CSR public-key verification failed.'
            }
            $privateBytes = $rsa.ExportPkcs8PrivateKey()
            Write-NewFile $keyPath (Protect-Local $privateBytes)
            Write-NewFile $requestPath ([Text.Encoding]::ASCII.GetBytes($pem + "`n"))
            Write-Output "CSR created and signature verified (RSA 2048 / SHA256): $requestPath"
            Write-Output 'Private key is encrypted with Windows DPAPI for this Windows account. No key or password is printed.'
        } finally {
            if ($privateBytes) { [Array]::Clear($privateBytes, 0, $privateBytes.Length) }
            $rsa.Dispose()
        }
    }
    'ImportCertificate' {
        if (-not $CertificatePath) { throw 'CertificatePath is required: use the Apple Distribution .cer for this CSR.' }
        if ((Test-Path -LiteralPath $p12Path) -or (Test-Path -LiteralPath $passwordPath)) {
            throw 'A P12 or its protected password already exists. It will not be overwritten.'
        }
        [byte[]]$privateBytes = Unprotect-Local $keyPath
        $rsa = [HourSigning.RsaKeyImport]::Read($privateBytes)
        $certificate = $withKey = $null
        try {
            $certificate = [Security.Cryptography.X509Certificates.X509Certificate2]::new([IO.Path]::GetFullPath($CertificatePath))
            $name = $certificate.GetNameInfo([Security.Cryptography.X509Certificates.X509NameType]::SimpleName, $false)
            if ($name -notmatch '^(Apple Distribution|iPhone Distribution):') {
                throw 'The selected certificate is not an Apple iOS distribution certificate.'
            }
            if ($certificate.NotAfter.ToUniversalTime() -le [DateTime]::UtcNow -or $certificate.NotBefore.ToUniversalTime() -gt [DateTime]::UtcNow) {
                throw 'The certificate is not currently valid.'
            }
            # This also rejects a certificate issued for a different CSR/key.
            $withKey = [Security.Cryptography.X509Certificates.RSACertificateExtensions]::CopyWithPrivateKey($certificate, $rsa)
            $random = [Security.Cryptography.RandomNumberGenerator]::GetBytes(32)
            $password = [Convert]::ToBase64String($random)
            $pfx = $withKey.Export([Security.Cryptography.X509Certificates.X509ContentType]::Pfx, $password)
            Write-NewFile $p12Path $pfx
            Write-NewFile $passwordPath (Protect-Local ([Text.Encoding]::UTF8.GetBytes($password)))
            Write-Output 'Apple certificate matched the private key; encrypted P12 created. Nothing was uploaded.'
        } finally {
            [Array]::Clear($privateBytes, 0, $privateBytes.Length)
            $rsa.Dispose()
            if ($withKey) { $withKey.Dispose() }
            if ($certificate) { $certificate.Dispose() }
        }
    }
    'CopySecret' {
        if (-not $SecretName) { throw 'SecretName is required.' }
        $value = switch ($SecretName) {
            'HOUR_CERTIFICATE_P12_BASE64' { [Convert]::ToBase64String([IO.File]::ReadAllBytes($p12Path)) }
            'HOUR_P12_PASSWORD' { [Text.Encoding]::UTF8.GetString((Unprotect-Local $passwordPath)) }
            { $_ -in 'HOUR_APPSTORE_PROFILE_BASE64', 'HOUR_WIDGET_APPSTORE_PROFILE_BASE64' } {
                if (-not $ProfilePath) { throw 'ProfilePath is required.' }
                [Convert]::ToBase64String([IO.File]::ReadAllBytes([IO.Path]::GetFullPath($ProfilePath)))
            }
        }
        # Deliberately never emit the value to the console, logs, or chat.
        Set-Clipboard -Value $value
        $value = $null
        Write-Output "Copied $SecretName to the clipboard. Paste directly into GitHub Actions Secrets."
    }
}
