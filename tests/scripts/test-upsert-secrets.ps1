# Tests for scripts/upsert-secrets.ps1 using stubbed `aws` and `terraform` functions.
# Run: powershell -NoProfile -File tests\scripts\test-upsert-secrets.ps1
$ErrorActionPreference = 'Continue'
$work = Join-Path ([System.IO.Path]::GetTempPath()) ("ups-" + [guid]::NewGuid().ToString('N'))
New-Item -ItemType Directory $work | Out-Null

$global:log = @()
$global:cap = $null
$global:desc = 0
$global:tfout = $null

function global:aws {
  $global:log += ($args -join ' ')
  $global:log += "ENC=$($env:AWS_CLI_FILE_ENCODING)"
  $sub = $args[1]
  if ($sub -eq 'describe-secret') {
    if ($global:desc -eq 0) { $global:LASTEXITCODE = 0 }
    else { $global:LASTEXITCODE = 254; 'An error occurred (ResourceNotFoundException)' }
    return
  }
  if ($sub -in 'put-secret-value', 'create-secret') {
    $i = [array]::IndexOf($args, '--secret-string')
    $p = $args[$i + 1] -replace '^file://', ''
    $global:cap = Get-Content -Raw -LiteralPath $p
    $global:LASTEXITCODE = 0
  }
}
function global:terraform {
  if ($global:tfout) { $global:LASTEXITCODE = 0; $global:tfout } else { $global:LASTEXITCODE = 1 }
}

$script = (Resolve-Path (Join-Path $PSScriptRoot '..\..\scripts\upsert-secrets.ps1')).Path
$results = New-Object System.Collections.Generic.List[object]
function Check([string]$Name, [bool]$Ok) { $results.Add([pscustomobject]@{ Name = $Name; Ok = $Ok }) }
function Reset-Stubs { $global:log = @(); $global:cap = $null; $global:desc = 0; $global:tfout = $null }
function Write-Env([string]$Name, [string]$Text) { [IO.File]::WriteAllText((Join-Path $work $Name), $Text); Join-Path $work $Name }

Reset-Stubs; & $script *>$null
Check 'no_args_exit1_no_aws' ($LASTEXITCODE -eq 1 -and $global:log.Count -eq 0)

Reset-Stubs; & $script -EnvFile (Join-Path $work 'nope.env') -SecretId x *>$null
Check 'missing_file_exit1_no_aws' ($LASTEXITCODE -eq 1 -and $global:log.Count -eq 0)

Reset-Stubs; $f = Write-Env 'empty.env' "# c`r`n`r`n"; & $script -EnvFile $f -SecretId x *>$null
Check 'empty_file_exit1_no_overwrite' ($LASTEXITCODE -eq 1 -and $global:log.Count -eq 0)

Reset-Stubs
$f = Write-Env 'edge.env' "A=1`r`nB=`"two words`"`r`n# c`r`n`r`nC=x=y`r`nD=has#hash`r`nexport E=exported`r`nF='single quoted'`r`nSECRET=SUPERSECRET`r`n"
$out = & $script -EnvFile $f -SecretId acme/prod/app *>&1 | Out-String
$code = $LASTEXITCODE
$o = $global:cap | ConvertFrom-Json
Check 'edge_cases_parsed' ($code -eq 0 -and $o.A -eq '1' -and $o.B -eq 'two words' -and $o.C -eq 'x=y' -and $o.D -eq 'has#hash' -and $o.E -eq 'exported' -and $o.F -eq 'single quoted' -and $o.SECRET -eq 'SUPERSECRET')
Check 'never_prints_values' (-not ($out -match 'SUPERSECRET') -and -not (($global:log -join ' ') -match 'SUPERSECRET'))
Check 'uses_secret_id' (($global:log -join '|') -match 'put-secret-value --secret-id acme/prod/app')

$one = Write-Env 'one.env' "A=1`n"

Reset-Stubs; $env:AWS_CLI_FILE_ENCODING = $null; & $script -EnvFile $one -SecretId my/secret *>$null
Check 'forces_utf8_file_encoding_for_aws_cli' ($LASTEXITCODE -eq 0 -and (($global:log -join '|') -match 'ENC=UTF-8') -and -not (($global:log -join '|') -match 'ENC=\|'))

Reset-Stubs; $global:tfout = '["acme/prod/app"]'; & $script -EnvFile $one *>$null
Check 'tf_fallback_single' ($LASTEXITCODE -eq 0 -and (($global:log -join '|') -match 'put-secret-value --secret-id acme/prod/app'))

Reset-Stubs; $global:tfout = '["a/b/app","a/b/db"]'; & $script -EnvFile $one *>$null
Check 'tf_multiple_requires_secret_id' ($LASTEXITCODE -eq 1 -and $global:log.Count -eq 0)

Reset-Stubs; $global:desc = 1; & $script -EnvFile $one -SecretId brand/new *>$null
Check 'creates_secret_when_missing' ($LASTEXITCODE -eq 0 -and (($global:log -join '|') -match 'create-secret --name brand/new') -and -not (($global:log -join '|') -match 'put-secret-value'))

Reset-Stubs; $f = Write-Env 'bad.env' "BAD KEY=1`n"; & $script -EnvFile $f -SecretId x *>$null
Check 'invalid_key_name_fails_before_aws' ($LASTEXITCODE -eq 1 -and $global:log.Count -eq 0)

Reset-Stubs; $f = Write-Env 'case.env' ((@('api_key=lower', 'API_KEY=upper') -join "`n") + "`n"); & $script -EnvFile $f -SecretId x *>$null
# Inspect the raw JSON: Windows PowerShell's ConvertFrom-Json rejects keys differing only by case.
Check 'case_colliding_keys_are_both_kept' ($LASTEXITCODE -eq 0 -and $global:cap -cmatch '"api_key":"lower"' -and $global:cap -cmatch '"API_KEY":"upper"')

Reset-Stubs
$inlineLines = @(
  'G=plain # trailing comment',
  'H="quoted # keep" # real comment',
  'I=a#b',
  "J='single # keep'   # c",
  "K=value`t# tab comment",
  'L="a"b"'
)
$f = Write-Env 'inline.env' (($inlineLines -join "`n") + "`n")
& $script -EnvFile $f -SecretId x *>$null
$o = $global:cap | ConvertFrom-Json
Check 'inline_comments_stripped_only_when_unquoted_or_after_quote' ($LASTEXITCODE -eq 0 -and $o.G -ceq 'plain' -and $o.H -ceq 'quoted # keep' -and $o.I -ceq 'a#b' -and $o.J -ceq 'single # keep' -and $o.K -ceq 'value' -and $o.L -ceq 'a"b')

Remove-Item -Recurse -Force $work
$failed = 0
foreach ($r in $results) {
  if ($r.Ok) { "ok   $($r.Name)" } else { "FAIL $($r.Name)"; $failed++ }
}
"passed: $($results.Count - $failed)  failed: $failed"
exit $failed
