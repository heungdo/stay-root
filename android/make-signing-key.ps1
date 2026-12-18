# STAY ROOT 안드로이드 앱 서명 키 만들기 (한 번만 실행해요)
#
# 하는 일
#  1) 비밀번호를 직접 입력받아(화면에 안 보여요) 서명 키 파일을 만들어요.
#     → 저장소 밖, 내 컴퓨터의  %USERPROFILE%\stay-root-signing\stay-root-release.p12
#  2) -Upload 를 붙이면, 키 파일과 비밀번호를 GitHub 저장소의 Secrets(암호화된 비밀 칸)에 넣어요.
#     코드·커밋에는 절대 들어가지 않고, GitHub Actions가 APK에 서명할 때만 잠깐 꺼내 써요.
#
# 실행
#   powershell -NoProfile -ExecutionPolicy Bypass -File android\make-signing-key.ps1 -Upload
#
# 주의: 이 키 파일과 비밀번호를 잃어버리면, 이미 설치한 앱을 같은 앱으로 업데이트할 수 없어요.
#       USB나 비밀번호 관리자 등에 따로 보관해 두세요. 남에게 보내지 마세요.
param(
  [switch]$Upload,
  [string]$Repo = 'heungdo/stay-root'
)
$ErrorActionPreference = 'Stop'
$dir = Join-Path $env:USERPROFILE 'stay-root-signing'
$file = Join-Path $dir 'stay-root-release.p12'
$alias = 'stayroot'

if (Test-Path $file) {
  Write-Host "이미 서명 키가 있어요: $file" -ForegroundColor Yellow
  Write-Host '새로 만들면 예전 키로 서명한 앱과 다른 앱이 돼요. 그대로 쓸게요.'
} else {
  $p1 = Read-Host '서명 키 비밀번호 (8자 이상, 화면에 안 보여요)' -AsSecureString
  $p2 = Read-Host '한 번 더' -AsSecureString
  $a = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($p1))
  $b = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($p2))
  if ($a -ne $b) { throw '두 비밀번호가 달라요. 다시 실행해 주세요.' }
  if ($a.Length -lt 8) { throw '비밀번호는 8자 이상이어야 해요.' }

  # RSA 2048 키와 30년짜리 자체 서명 인증서 (안드로이드 앱 서명은 이 방식이면 돼요)
  $rsa = [System.Security.Cryptography.RSA]::Create(2048)
  $dn = New-Object System.Security.Cryptography.X509Certificates.X500DistinguishedName 'CN=STAY ROOT, O=STAY ROOT (bootcamp), C=KR'
  $req = New-Object System.Security.Cryptography.X509Certificates.CertificateRequest $dn, $rsa, ([System.Security.Cryptography.HashAlgorithmName]::SHA256), ([System.Security.Cryptography.RSASignaturePadding]::Pkcs1)
  $cert = $req.CreateSelfSigned([DateTimeOffset]::UtcNow.AddDays(-1), [DateTimeOffset]::UtcNow.AddYears(30))
  $cert.FriendlyName = $alias
  New-Item -ItemType Directory -Force $dir | Out-Null
  [IO.File]::WriteAllBytes($file, $cert.Export([System.Security.Cryptography.X509Certificates.X509ContentType]::Pkcs12, $a))
  $cert.Dispose(); $rsa.Dispose()
  Write-Host "서명 키를 만들었어요: $file" -ForegroundColor Green
  $p1.Dispose(); $p2.Dispose(); $b = $null
}

if (-not $Upload) { Write-Host 'GitHub에 넣으려면 -Upload 를 붙여 다시 실행하세요.'; return }

if (-not $a) {
  $p = Read-Host '서명 키 비밀번호 (GitHub Secrets에 넣을 거예요)' -AsSecureString
  $a = [Runtime.InteropServices.Marshal]::PtrToStringBSTR([Runtime.InteropServices.Marshal]::SecureStringToBSTR($p))
}
# 비밀번호가 맞는지 키 파일을 열어 확인
try { $check = New-Object System.Security.Cryptography.X509Certificates.X509Certificate2 $file, $a; $check.Dispose() }
catch { throw '비밀번호가 서명 키와 맞지 않아요.' }

$b64 = [Convert]::ToBase64String([IO.File]::ReadAllBytes($file))
gh secret set STAY_KEYSTORE_BASE64 --repo $Repo --body $b64
gh secret set STAY_KEYSTORE_PASSWORD --repo $Repo --body $a
gh secret set STAY_KEY_ALIAS --repo $Repo --body $alias
$a = $null; $b64 = $null
Write-Host "GitHub Secrets에 넣었어요 ($Repo): STAY_KEYSTORE_BASE64, STAY_KEYSTORE_PASSWORD, STAY_KEY_ALIAS" -ForegroundColor Green
Write-Host '이제 GitHub Actions의 [안드로이드 앱(APK) 만들기]를 실행하면 정식 서명된 APK가 나와요.'
