# Updates the account photos on the website from the PIC CANVA folder
$ErrorActionPreference = 'Stop'
$source = Join-Path $env:USERPROFILE 'Downloads\PIC CANVA'
$skip = 2000, 10000   # numbers that are not accounts (vouches and price list)

$site = $PSScriptRoot
$page = Join-Path $site 'index.html'
$accounts = Join-Path $site 'accounts'
$thumbs = Join-Path $accounts 'thumbs'

Add-Type -AssemblyName System.Drawing

$photos = @(Get-ChildItem -LiteralPath $source -File |
    Where-Object { $_.Name -match '^\((\d+)\)\.(jpg|jpeg|png)$' -and $skip -notcontains [int]$Matches[1] } |
    Sort-Object { [int]($_.BaseName.Trim('(', ')')) } -Descending)
if ($photos.Count -eq 0) { throw "No account photos like (992).jpg found in $source" }

$html = [IO.File]::ReadAllText($page)
if ($html -notmatch 'const COUNT=\d+;') { throw 'Could not find COUNT in index.html' }

$codec = [Drawing.Imaging.ImageCodecInfo]::GetImageEncoders() | Where-Object { $_.MimeType -eq 'image/jpeg' }

function Save-Small($image, $maxWidth, $quality, $path) {
    $width = [Math]::Min($maxWidth, $image.Width)
    $height = [int][Math]::Round($image.Height * $width / $image.Width)
    $bitmap = New-Object Drawing.Bitmap $width, $height
    $g = [Drawing.Graphics]::FromImage($bitmap)
    $g.Clear([Drawing.Color]::White)
    $g.InterpolationMode = 'HighQualityBicubic'
    $g.DrawImage($image, 0, 0, $width, $height)
    $options = New-Object Drawing.Imaging.EncoderParameters 1
    $options.Param[0] = New-Object Drawing.Imaging.EncoderParameter ([Drawing.Imaging.Encoder]::Quality), ([long]$quality)
    $bitmap.Save($path, $codec, $options)
    $g.Dispose(); $bitmap.Dispose()
}

# make everything in a temporary folder first, so a failure leaves the website as it was
$temp = Join-Path ([IO.Path]::GetTempPath()) ('accounts-' + [Guid]::NewGuid())
New-Item -ItemType Directory -Path (Join-Path $temp 'thumbs') | Out-Null
$n = 0
foreach ($photo in $photos) {
    $n++
    Write-Host "$n of $($photos.Count): $($photo.Name)"
    $image = [Drawing.Image]::FromFile($photo.FullName)
    Save-Small $image 1600 82 (Join-Path $temp "$n.jpg")
    Save-Small $image 640 80 (Join-Path $temp "thumbs\$n.jpg")
    $image.Dispose()
}

New-Item -ItemType Directory -Force -Path $thumbs | Out-Null
Get-ChildItem -LiteralPath $accounts, $thumbs -File | Where-Object { $_.Name -match '^\d+\.jpg$' } | Remove-Item
Copy-Item (Join-Path $temp '*.jpg') $accounts
Copy-Item (Join-Path $temp 'thumbs\*.jpg') $thumbs
Remove-Item -Recurse -Force $temp

$html = $html -replace 'const COUNT=\d+;', "const COUNT=$n;"
[IO.File]::WriteAllText($page, $html, (New-Object Text.UTF8Encoding $false))

Write-Host ""
Write-Host "Done, $n accounts are ready. Now push to GitHub." -ForegroundColor Green
