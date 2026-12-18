#requires -Version 5.1
# 从独立可信来源取得本脚本。它只比对指定版本的固定摘要，不启动或安装任何文件。
# powershell.exe -NoProfile -File .\verify-installer.ps1 -Folder .\v0.6.53
[CmdletBinding()]
param([Parameter(Position=0)][ValidateNotNullOrEmpty()][string] $Folder = $PSScriptRoot)

$ErrorActionPreference = 'Stop'
$Version = '0.6.53'
$SetupHash = '4d808766ab964a815dedc792005d2cf3ee73ff8a957991b8f319287c24b74f44'
$ManifestHash = '2d7e09b3bef560a0197edc6ae6c7147745b52d3fb0cde57859024183d5ea77ff'
$SignatureHash = '524074789c8d05e4be0ef7f7340b8a1cb288e4124a13120636bc88433a551d9f'
$KeyHash = 'ae60569486ee75fbe538102f53c5c5da7e673b7f51b2bc6bf0596e9a95627e2f'

function Get-ToolboxDigest([object] $InputData) {
    $sha = [Security.Cryptography.SHA256]::Create()
    try {
        $bytes = $sha.ComputeHash($InputData)
        return [BitConverter]::ToString($bytes).Replace('-', '').ToLowerInvariant()
    } finally {
        $sha.Dispose()
    }
}

function Confirm-ToolboxFile([string] $Name, [string] $Expected, [long] $Size) {
    $item = [IO.FileInfo]::new([IO.Path]::Combine($DirectoryPath, $Name))
    if (!$item.Exists -or ($item.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
        throw "未找到普通文件 $Name。请把三个原始附件放在同一个本地文件夹中。"
    }
    $stream = $item.Open([IO.FileMode]::Open, [IO.FileAccess]::Read, [IO.FileShare]::Read)
    try {
        if (($Size -gt 0 -and $stream.Length -ne $Size) -or (Get-ToolboxDigest $stream) -cne $Expected) {
            throw "$Name 的内容与 v$Version 正式版不符。"
        }
        Write-Output "通过  $Name"
    } finally {
        $stream.Dispose()
    }
}

try {
    foreach ($pin in @($SetupHash, $ManifestHash, $SignatureHash)) {
        if ($pin -cnotmatch '\A[0-9a-f]{64}\z') { throw '本脚本缺少正式发布摘要。' }
    }
    $key = [Convert]::FromBase64String('YImiAfhD+6UgmVX+QGLCBE/ndXB/D0oyj8RqJp9+sA4=')
    if ((Get-ToolboxDigest $key) -cne $KeyHash) { throw '脚本所附的发布公钥与预期不符。' }
    $manifest = [Text.Encoding]::ASCII.GetBytes("# R3E release v$Version`n$SetupHash  R3E-Toolbox-Setup.exe`n")
    if ((Get-ToolboxDigest $manifest) -cne $ManifestHash) { throw '脚本中的版本号与清单摘要不一致。' }

    $DirectoryPath = $ExecutionContext.SessionState.Path.GetUnresolvedProviderPathFromPSPath($Folder)
    if ($DirectoryPath.StartsWith('\\')) { throw '请使用本地文件夹。' }
    for ($dir = [IO.DirectoryInfo]::new($DirectoryPath); $null -ne $dir; $dir = $dir.Parent) {
        if (!$dir.Exists -or ($dir.Attributes -band [IO.FileAttributes]::ReparsePoint)) {
            throw '请选择存在且没有重定向的本地文件夹。'
        }
    }
    Confirm-ToolboxFile 'SHA256SUMS.txt' $ManifestHash $manifest.Length
    Confirm-ToolboxFile 'SHA256SUMS.sig' $SignatureHash 64
    Confirm-ToolboxFile 'R3E-Toolbox-Setup.exe' $SetupHash 0
    Write-Output "三个文件均与 R3E 工具箱 v$Version 的固定 SHA-256 摘要一致。未运行安装包。"
    Write-Output "发布公钥 SHA-256  $KeyHash"
    Write-Output '本次比对了签名文件的摘要。如需直接验证 Ed25519 签名，请使用 verify-installer.cjs。'
} catch {
    [Console]::Error.WriteLine("校验失败。请勿运行安装包。$($_.Exception.Message)")
    exit 1
}
exit 0
