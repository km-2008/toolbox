param(
    [string]$Root = $PSScriptRoot,
    [switch]$Quiet
)

$ErrorActionPreference = 'Stop'
$issues = New-Object System.Collections.Generic.List[string]

function Add-Issue([string]$msg) {
    $issues.Add($msg)
    if (-not $Quiet) { Write-Host "[ISSUE] $msg" }
}

# 1) Every tool dir must have README.md with required sections
$toolsDir = Join-Path $Root 'tools'
if (Test-Path -LiteralPath $toolsDir) {
    Get-ChildItem -LiteralPath $toolsDir -Directory | ForEach-Object {
        $readme = Join-Path $_.FullName 'README.md'
        if (-not (Test-Path -LiteralPath $readme)) {
            Add-Issue "missing README.md: $($_.Name)"
        } else {
            $text = Get-Content -LiteralPath $readme -Raw -Encoding UTF8
            # "## yongtu" / "## yongfa" headings (kept ASCII-safe for PS 5.1)
            $hUse = '## ' + [char]0x7528 + [char]0x9014
            $hHow = '## ' + [char]0x7528 + [char]0x6CD5
            foreach ($sec in @($hUse, $hHow)) {
                if ($text -notmatch [regex]::Escape($sec)) {
                    Add-Issue "README missing section '$sec': $($_.Name)"
                }
            }
        }
    }
}

# 2) Secret / local-path scan over text files
$patterns = @(
    @{ Name = 'private-key'; Regex = '-----BEGIN [A-Z ]*PRIVATE KEY-----' },
    @{ Name = 'github-token'; Regex = 'gh[pousr]_[A-Za-z0-9]{20,}' },
    @{ Name = 'openai-style-key'; Regex = '(?<![A-Za-z0-9])sk-[A-Za-z0-9_-]{20,}' },
    @{ Name = 'aws-key'; Regex = 'AKIA[0-9A-Z]{16}' },
    @{ Name = 'local-user-path'; Regex = '[A-Za-z]:\\Users\\[^\\\s]+' },
    @{ Name = 'lan-ip'; Regex = '\b192\.168\.\d{1,3}\.\d{1,3}\b' },
    @{ Name = 'tailscale-ip'; Regex = '\b100\.\d{1,3}\.\d{1,3}\.\d{1,3}\b' }
)

$skipDirs = @('.git', 'node_modules', 'dist', 'build', 'bin', 'obj', '__pycache__')
Get-ChildItem -LiteralPath $Root -Recurse -File -Force | Where-Object {
    $rel = $_.FullName.Substring($Root.Length).TrimStart('\')
    $parts = $rel -split '\\'
    -not ($parts | Where-Object { $skipDirs -contains $_ })
} | ForEach-Object {
    $f = $_
    if ($f.Length -gt 2MB) { return }
    $ext = $f.Extension.ToLowerInvariant()
    if ($ext -in @('.png','.jpg','.jpeg','.gif','.webp','.mp4','.mkv','.zip','.7z','.exe','.dll','.pdf')) { return }
    $content = Get-Content -LiteralPath $f.FullName -Raw -Encoding UTF8 -ErrorAction SilentlyContinue
    if ($null -eq $content) { return }
    foreach ($p in $patterns) {
        if ($content -match $p.Regex) {
            $rel = $f.FullName.Substring($Root.Length).TrimStart('\')
            Add-Issue "$($p.Name) in $rel"
        }
    }
}

if ($issues.Count -eq 0) {
    Write-Host 'OK: no issues found.'
    exit 0
}
Write-Host "FAIL: $($issues.Count) issue(s)."
exit 1
