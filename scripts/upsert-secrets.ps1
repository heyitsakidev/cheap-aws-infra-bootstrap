<#
.SYNOPSIS
  Upsert the KEY=VALUE pairs of an env file into an AWS Secrets Manager secret
  (stored as ONE JSON object: {"KEY":"VALUE",...}).

.DESCRIPTION
  -EnvFile   REQUIRED. Always name it explicitly (dev.env, staging.env, prod.env, ...).
             It is never defaulted, discovered, or derived.
  -SecretId  Optional. If omitted, the id is read from `terraform output -json secret_ids`
             in the current directory (whichever environment is initialized). If Terraform
             reports more than one secret, pass -SecretId.

  Env file rules: KEY=VALUE per line; blank lines and lines starting with # are ignored;
  an optional leading `export `; the value is everything after the first `=`. A quoted value
  (single or double quotes) is taken literally between the quotes. An unquoted value ends at
  whitespace followed by `#` (inline comment); a `#` without leading whitespace is kept (a#b).
  Keys are case-sensitive. CRLF is accepted. Values are never printed.

  Exit codes: 0 ok, 1 usage/validation error, 2 AWS failure.

.EXAMPLE
  .\scripts\upsert-secrets.ps1 -EnvFile .\prod.env
  .\scripts\upsert-secrets.ps1 -EnvFile .\prod.env -SecretId myproject/prod/app
#>
[CmdletBinding()]
param(
  [string]$EnvFile,
  [string]$SecretId
)

$ErrorActionPreference = 'Continue'

function Fail([string]$Message) {
  [Console]::Error.WriteLine("error: $Message")
  exit 1
}

if ([string]::IsNullOrWhiteSpace($EnvFile)) {
  [Console]::Error.WriteLine('Usage: upsert-secrets.ps1 -EnvFile <env-file> [-SecretId <name-or-arn>]')
  Fail 'the env file is required (e.g. dev.env, prod.env)'
}
if (-not (Test-Path -LiteralPath $EnvFile -PathType Leaf)) { Fail "env file not found: $EnvFile" }

# --- parse ---------------------------------------------------------------------
# Case-SENSITIVE ordered dictionary: [ordered]@{} would merge api_key and API_KEY.
$pairs = New-Object System.Collections.Specialized.OrderedDictionary -ArgumentList ([System.StringComparer]::Ordinal)
$lineNo = 0
foreach ($raw in [System.IO.File]::ReadAllLines((Resolve-Path -LiteralPath $EnvFile).Path)) {
  $lineNo++
  $line = $raw.TrimEnd("`r").TrimStart()
  if ($line -eq '' -or $line.StartsWith('#')) { continue }
  if ($line.StartsWith('export ')) { $line = $line.Substring(7) }
  $eq = $line.IndexOf('=')
  if ($eq -lt 0) { Fail "line ${lineNo}: expected KEY=VALUE" }
  $key = $line.Substring(0, $eq).Trim()
  $value = $line.Substring($eq + 1).Trim()
  if ($key -notmatch '^[A-Za-z_][A-Za-z0-9_]*$') { Fail "line ${lineNo}: invalid key name" }
  if ($value.Length -gt 0 -and ($value[0] -eq '"' -or $value[0] -eq "'")) {
    # Quoted: take the text up to the first closing quote when only whitespace or a
    # `# comment` follows it. Otherwise fall back to stripping one outer pair of quotes.
    $quote = $value[0]
    $handled = $false
    $rest = $value.Substring(1)
    $close = $rest.IndexOf([string]$quote)
    if ($close -ge 0) {
      $after = $rest.Substring($close + 1).TrimStart()
      if ($after -eq '' -or $after.StartsWith('#')) {
        $value = $rest.Substring(0, $close)
        $handled = $true
      }
    }
    if (-not $handled -and $value.Length -ge 2 -and $value[$value.Length - 1] -eq $quote) {
      $value = $value.Substring(1, $value.Length - 2)
    }
  }
  else {
    # Unquoted: whitespace followed by # starts an inline comment (a # with no
    # whitespace before it is part of the value, e.g. a#b).
    $m = [regex]::Match($value, '\s#')
    if ($m.Success) { $value = $value.Substring(0, $m.Index).TrimEnd() }
  }
  $pairs[$key] = $value
}

if ($pairs.Count -eq 0) {
  Fail "no KEY=VALUE pairs found in $EnvFile; refusing to overwrite the secret with an empty value"
}

# --- resolve the target secret --------------------------------------------------
if ([string]::IsNullOrWhiteSpace($SecretId)) {
  $tfJson = & terraform output -json secret_ids 2>$null
  if ($LASTEXITCODE -ne 0) {
    Fail "no -SecretId given and 'terraform output -json secret_ids' failed (run from an initialized environment, or pass -SecretId)"
  }
  # Windows PowerShell 5.1 emits a parsed JSON array as ONE object; piping through
  # ForEach-Object forces it to enumerate so Count is the number of secrets.
  $parsed = ($tfJson | Out-String) | ConvertFrom-Json
  $ids = @($parsed | ForEach-Object { $_ })
  if ($ids.Count -eq 1) { $SecretId = [string]$ids[0] }
  elseif ($ids.Count -eq 0) { Fail 'Terraform reports no secrets; pass -SecretId' }
  else { Fail "Terraform reports $($ids.Count) secrets; pass -SecretId to choose one" }
}

# --- write payload (UTF-8, no BOM) to a private temp file -------------------------
$payloadPath = Join-Path ([System.IO.Path]::GetTempPath()) ("upsert-secrets-" + [guid]::NewGuid().ToString('N') + '.json')
try {
  $json = $pairs | ConvertTo-Json -Compress
  [System.IO.File]::WriteAllText($payloadPath, $json, (New-Object System.Text.UTF8Encoding($false)))
  $payloadUri = 'file://' + ($payloadPath -replace '\\', '/')

  # --- upsert -------------------------------------------------------------------
  # The payload is UTF-8 JSON. AWS CLI v2 reads file:// text in the locale encoding
  # (cp1252 on most Windows machines), which would silently corrupt non-ASCII values.
  $env:AWS_CLI_FILE_ENCODING = 'UTF-8'
  $describeOut = (& aws secretsmanager describe-secret --secret-id $SecretId 2>&1 | Out-String)
  if ($LASTEXITCODE -eq 0) {
    & aws secretsmanager put-secret-value --secret-id $SecretId --secret-string $payloadUri | Out-Null
    if ($LASTEXITCODE -ne 0) { [Console]::Error.WriteLine('error: put-secret-value failed'); exit 2 }
    Write-Output "Updated secret '$SecretId' with $($pairs.Count) key(s)."
  }
  elseif ($describeOut -match 'ResourceNotFoundException') {
    & aws secretsmanager create-secret --name $SecretId --secret-string $payloadUri | Out-Null
    if ($LASTEXITCODE -ne 0) { [Console]::Error.WriteLine('error: create-secret failed'); exit 2 }
    Write-Output "Created secret '$SecretId' with $($pairs.Count) key(s)."
  }
  else {
    [Console]::Error.WriteLine("error: could not describe secret '$SecretId':")
    [Console]::Error.WriteLine($describeOut)
    exit 2
  }
}
finally {
  Remove-Item -LiteralPath $payloadPath -Force -ErrorAction SilentlyContinue
}
