param([string]$Lua = 'lua')

$ErrorActionPreference = 'Stop'
$interpreter = (Get-Command $Lua -CommandType Application -ErrorAction Stop).Source
Push-Location -LiteralPath (Join-Path $PSScriptRoot '..')
try {
    $suites = @(Get-ChildItem -LiteralPath $PSScriptRoot -File -Filter '*.lua' | Sort-Object Name)
    if ($suites.Count -eq 0) { throw 'No Farm Watch test suites found.' }
    foreach ($suite in $suites) {
        & $interpreter -e 'unpack = unpack or table.unpack; loadstring = loadstring or load' $suite.FullName
        if ($LASTEXITCODE -ne 0) { throw "Failed suite $($suite.Name)" }
    }
    Write-Output "$($suites.Count) Farm Watch suites passed."
} finally {
    Pop-Location
}
