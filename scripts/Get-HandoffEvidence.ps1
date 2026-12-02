<#
.SYNOPSIS
Signs in with the approved read-only onboarding app, then lists, downloads, and extracts text from every file in a CSM SharePoint handoff folder.

.DESCRIPTION
Read-only. Writes copies and extracted text to a temporary folder outside the repository, plus manifest.json.
Text is extracted on this computer only: Word, Excel, and PowerPoint XML is parsed, and PDFs and images are read with Windows OCR.
Nothing is sent to an external or AI service. Delete the output folder after the intake record is written.

.EXAMPLE
.\scripts\Get-HandoffEvidence.ps1 -FolderUrl 'https://contoso.sharepoint.com/sites/x/Shared%20Documents/Forms/AllItems.aspx?id=...'
#>
[CmdletBinding()]
param(
    [Parameter(Mandatory)]
    [string] $FolderUrl,

    [string] $OutputPath = (Join-Path $env:TEMP ("mgp-handoff-" + (Get-Date -Format 'yyyyMMdd-HHmmss'))),

    # Use when a browser cannot open on this computer. The code and URL are printed for the user.
    [switch] $DeviceCode
)

$ErrorActionPreference = 'Stop'

# Windows OCR (WinRT) is available only in Windows PowerShell 5.1.
if ($PSVersionTable.PSEdition -eq 'Core') {
    $arguments = @('-NoProfile', '-ExecutionPolicy', 'Bypass', '-File', $PSCommandPath, '-FolderUrl', $FolderUrl, '-OutputPath', $OutputPath)
    if ($DeviceCode) { $arguments += '-DeviceCode' }
    & "$env:SystemRoot\System32\WindowsPowerShell\v1.0\powershell.exe" @arguments
    exit $LASTEXITCODE
}

# Read-only onboarding connections. Keep in sync with $script:OnboardingTargets in Test-DeveloperSetup.ps1.
$targets = @(
    [pscustomobject]@{
        Name = 'Community Essentials'
        Host = 'communityessentials.sharepoint.com'
        ConnectionName = 'mgp-onboarding-community-essentials'
        AppId = 'c894f981-7ffe-4aeb-aa2b-c71f179f35c8'
        TenantId = 'ce08ca1a-3a87-472b-affa-217b4d4793ce'
    }
)

function Write-Step([string] $Message) { Write-Host "==> $Message" -ForegroundColor Cyan }

function Resolve-FolderLocation([string] $Url) {
    $uri = $null
    if (-not [uri]::TryCreate($Url.Trim(), [UriKind]::Absolute, [ref] $uri) -or $uri.Scheme -ne 'https' -or
        -not $uri.Host.EndsWith('.sharepoint.com', [StringComparison]::OrdinalIgnoreCase)) {
        throw 'BLOCKER: Provide the HTTPS SharePoint folder URL (host ending in .sharepoint.com).'
    }
    if ($uri.AbsolutePath -match '^/:[a-z]:/') {
        throw 'BLOCKER: Sharing links are not supported. Open the folder in the document library and copy the browser address instead.'
    }
    $folder = $null
    foreach ($pair in $uri.Query.TrimStart('?').Split('&')) {
        $parts = $pair.Split('=', 2)
        if ($parts[0] -eq 'id' -and $parts.Count -eq 2) { $folder = [uri]::UnescapeDataString($parts[1].Replace('+', ' ')) }
    }
    if (-not $folder) {
        $folder = [uri]::UnescapeDataString($uri.AbsolutePath) -replace '/Forms/[^/]+\.aspx$', ''
    }
    $segments = $folder.Trim('/').Split('/')
    if ($segments.Count -lt 3 -or $segments[0] -notin @('sites', 'teams')) {
        throw "BLOCKER: Could not find a /sites/ or /teams/ folder path in the URL. Folder path read: $folder"
    }
    [pscustomobject]@{
        Host = $uri.Host
        SiteUrl = "https://$($uri.Host)/$($segments[0])/$($segments[1])"
        FolderPath = '/' + $folder.Trim('/')
    }
}

$m365 = Get-Command 'm365.cmd' -ErrorAction SilentlyContinue
if (-not $m365) { $m365 = Get-Command 'm365' -ErrorAction SilentlyContinue }
if (-not $m365) {
    throw 'BLOCKER: Microsoft 365 CLI (m365) is not installed. Run: npm install -g @pnp/cli-microsoft365 (or ask IT), then retry.'
}

function Invoke-M365([string[]] $Arguments) {
    $previous = $ErrorActionPreference
    try {
        $ErrorActionPreference = 'Continue'
        $output = @(& $m365.Source @Arguments 2>$null)
        return [pscustomobject]@{ ExitCode = $LASTEXITCODE; Output = (($output | ForEach-Object { "$_" }) -join "`n").Trim() }
    }
    finally { $ErrorActionPreference = $previous }
}

function Test-TargetLogin($Target) {
    $result = Invoke-M365 @('status', '--output', 'json')
    if ($result.ExitCode -ne 0 -or -not $result.Output) { return $null }
    try { $status = $result.Output | ConvertFrom-Json } catch { return $null }
    if ($status -isnot [string] -and $status.appId -eq $Target.AppId -and $status.appTenant -eq $Target.TenantId -and $status.connectedAs) {
        return $status
    }
    return $null
}

function Connect-Target($Target) {
    $status = Test-TargetLogin $Target
    if (-not $status) {
        $null = Invoke-M365 @('connection', 'use', '--name', $Target.ConnectionName, '--output', 'none')
        $status = Test-TargetLogin $Target
    }
    if (-not $status) {
        $authType = if ($DeviceCode) { 'deviceCode' } else { 'browser' }
        if ($DeviceCode) {
            Write-Host "ACTION FOR USER: open https://microsoft.com/devicelogin, enter the code printed below, and sign in with your $($Target.Name) account." -ForegroundColor Yellow
        }
        else {
            Write-Host "ACTION FOR USER: a browser window is opening. Sign in with your $($Target.Name) account and accept the read-only 'MGP Developer Onboarding CLI' prompt if shown." -ForegroundColor Yellow
        }
        # Not captured, so the device code (or browser status) reaches the console.
        & $m365.Source login --authType $authType --appId $Target.AppId --tenant $Target.TenantId --connectionName $Target.ConnectionName
        $status = Test-TargetLogin $Target
        if (-not $status) {
            throw "BLOCKER: Sign-in to $($Target.Name) did not complete. Retry with -DeviceCode, or ask IT to confirm your account can use the onboarding app. No documents were accessed."
        }
    }
    Write-Step "Signed in to $($Target.Name) as $($status.connectedAs) (read-only onboarding app)."
}

function Get-RestHeaders([string] $Resource) {
    $token = Invoke-M365 @('util', 'accesstoken', 'get', '--resource', $Resource, '--output', 'text')
    if ($token.ExitCode -ne 0 -or -not $token.Output) {
        throw 'BLOCKER: Could not get a SharePoint token from the onboarding connection. Sign in again or ask IT to verify the app permission.'
    }
    @{ Authorization = "Bearer $($token.Output)"; Accept = 'application/json;odata=nometadata' }
}

function ConvertTo-PathLiteral([string] $Path) { [uri]::EscapeDataString($Path.Replace("'", "''")) }

function Get-FolderFiles([string] $SiteUrl, [string] $FolderPath, $Headers) {
    $uri = "$SiteUrl/_api/web/GetFolderByServerRelativePath(decodedurl='$(ConvertTo-PathLiteral $FolderPath)')?`$expand=Files,Folders&`$select=Files/Name,Files/ServerRelativeUrl,Files/Length,Files/TimeCreated,Files/TimeLastModified,Folders/Name,Folders/ServerRelativeUrl"
    $folder = Invoke-RestMethod -Method GET -Uri $uri -Headers $Headers -TimeoutSec 60 -MaximumRedirection 0
    foreach ($file in @($folder.Files)) { $file }
    foreach ($child in @($folder.Folders)) {
        if ($child.Name -ne 'Forms') { Get-FolderFiles $SiteUrl $child.ServerRelativeUrl $Headers }
    }
}

#region Text extraction (local only)
Add-Type -AssemblyName System.IO.Compression, System.IO.Compression.FileSystem

function Read-ZipXmlText([string] $Path, [string] $EntryPattern, [string] $TextNode, [string] $BlockNode) {
    $archive = [IO.Compression.ZipFile]::OpenRead($Path)
    try {
        $entries = $archive.Entries | Where-Object { $_.FullName -match $EntryPattern } |
            Sort-Object { [int] ([regex]::Match($_.FullName, '\d+').Value + '0') }, FullName
        $blocks = foreach ($entry in $entries) {
            $stream = $entry.Open()
            try {
                $settings = [Xml.XmlReaderSettings]::new()
                $settings.DtdProcessing = [Xml.DtdProcessing]::Prohibit
                $settings.XmlResolver = $null
                $xml = [Xml.XmlDocument]::new()
                $xml.XmlResolver = $null
                $reader = [Xml.XmlReader]::Create($stream, $settings)
                try { $xml.Load($reader) } finally { $reader.Dispose() }
            }
            finally { $stream.Dispose() }
            "--- $($entry.FullName) ---"
            # Office XML uses prefixed tags (w:p, a:t), so match on local name.
            foreach ($block in $xml.SelectNodes("//*[local-name()='$BlockNode']")) {
                ($block.SelectNodes(".//*[local-name()='$TextNode']") | ForEach-Object { $_.InnerText }) -join ''
            }
        }
        return ($blocks -join "`n")
    }
    finally { $archive.Dispose() }
}

$script:OcrReady = $false
function Initialize-Ocr {
    if ($script:OcrReady) { return }
    Add-Type -AssemblyName System.Runtime.WindowsRuntime
    $null = [Windows.Storage.StorageFile, Windows.Storage, ContentType = WindowsRuntime]
    $null = [Windows.Data.Pdf.PdfDocument, Windows.Data.Pdf, ContentType = WindowsRuntime]
    $null = [Windows.Media.Ocr.OcrEngine, Windows.Foundation, ContentType = WindowsRuntime]
    $null = [Windows.Graphics.Imaging.BitmapDecoder, Windows.Graphics, ContentType = WindowsRuntime]
    $null = [Windows.Storage.Streams.InMemoryRandomAccessStream, Windows.Storage.Streams, ContentType = WindowsRuntime]
    $methods = [System.WindowsRuntimeSystemExtensions].GetMethods() | Where-Object { $_.Name -eq 'AsTask' -and $_.GetParameters().Count -eq 1 }
    $script:AsTaskOperation = $methods | Where-Object { $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncOperation`1' } | Select-Object -First 1
    $script:AsTaskAction = $methods | Where-Object { $_.GetParameters()[0].ParameterType.Name -eq 'IAsyncAction' } | Select-Object -First 1
    $script:OcrEngine = [Windows.Media.Ocr.OcrEngine]::TryCreateFromUserProfileLanguages()
    if (-not $script:OcrEngine) { throw 'Windows OCR has no installed language.' }
    $script:OcrReady = $true
}

function Wait-WinRt($Operation, [Type] $ResultType) {
    $task = $script:AsTaskOperation.MakeGenericMethod($ResultType).Invoke($null, @($Operation))
    $null = $task.Wait(-1)
    $task.Result
}

function Read-StreamOcr($RandomAccessStream) {
    $decoder = Wait-WinRt ([Windows.Graphics.Imaging.BitmapDecoder]::CreateAsync($RandomAccessStream)) ([Windows.Graphics.Imaging.BitmapDecoder])
    $bitmap = Wait-WinRt ($decoder.GetSoftwareBitmapAsync()) ([Windows.Graphics.Imaging.SoftwareBitmap])
    $result = Wait-WinRt ($script:OcrEngine.RecognizeAsync($bitmap)) ([Windows.Media.Ocr.OcrResult])
    ($result.Lines | ForEach-Object { $_.Text }) -join "`n"
}

function Read-PdfOcr([string] $Path) {
    Initialize-Ocr
    $file = Wait-WinRt ([Windows.Storage.StorageFile]::GetFileFromPathAsync($Path)) ([Windows.Storage.StorageFile])
    $pdf = Wait-WinRt ([Windows.Data.Pdf.PdfDocument]::LoadFromFileAsync($file)) ([Windows.Data.Pdf.PdfDocument])
    $pages = for ($index = 0; $index -lt $pdf.PageCount; $index++) {
        $page = $pdf.GetPage($index)
        try {
            $stream = [Windows.Storage.Streams.InMemoryRandomAccessStream]::new()
            $options = [Windows.Data.Pdf.PdfPageRenderOptions]::new()
            $options.DestinationWidth = [uint32] [Math]::Min(2400, [Windows.Media.Ocr.OcrEngine]::MaxImageDimension)
            $task = $script:AsTaskAction.Invoke($null, @($page.RenderToStreamAsync($stream, $options)))
            $null = $task.Wait(-1)
            "--- page $($index + 1) of $($pdf.PageCount) ---"
            Read-StreamOcr $stream
        }
        finally { $page.Dispose() }
    }
    [pscustomobject]@{ Text = ($pages -join "`n"); Pages = $pdf.PageCount }
}

function Read-ImageOcr([string] $Path) {
    Initialize-Ocr
    $file = Wait-WinRt ([Windows.Storage.StorageFile]::GetFileFromPathAsync($Path)) ([Windows.Storage.StorageFile])
    $stream = Wait-WinRt ($file.OpenAsync([Windows.Storage.FileAccessMode]::Read)) ([Windows.Storage.Streams.IRandomAccessStream])
    Read-StreamOcr $stream
}

function Get-ExtractedText([string] $Path) {
    $extension = [IO.Path]::GetExtension($Path).ToLowerInvariant()
    switch ($extension) {
        '.docx' {
            $text = Read-ZipXmlText $Path '^word/(document|comments|footnotes|endnotes|header\d*|footer\d*)\.xml$' 't' 'p'
            return [pscustomobject]@{ Method = 'Word XML (includes comments, headers, footers)'; Text = $text; Pages = $null }
        }
        '.pptx' {
            $text = Read-ZipXmlText $Path '^ppt/(slides/slide\d+|notesSlides/notesSlide\d+)\.xml$' 't' 'p'
            return [pscustomobject]@{ Method = 'PowerPoint XML (slides and notes)'; Text = $text; Pages = $null }
        }
        '.xlsx' {
            $text = Read-ZipXmlText $Path '^xl/(sharedStrings|worksheets/sheet\d+)\.xml$' 't' 'si'
            $numbers = Read-ZipXmlText $Path '^xl/worksheets/sheet\d+\.xml$' 'v' 'c'
            return [pscustomobject]@{ Method = 'Excel XML (shared strings and cell values; layout not preserved)'; Text = "$text`n$numbers"; Pages = $null }
        }
        '.pdf' {
            $ocr = Read-PdfOcr $Path
            return [pscustomobject]@{ Method = 'Windows OCR of every rendered page (works for scanned and text PDFs; handwriting and colour attribution may be lost)'; Text = $ocr.Text; Pages = $ocr.Pages }
        }
        { $_ -in '.png', '.jpg', '.jpeg', '.tif', '.tiff', '.bmp' } {
            return [pscustomobject]@{ Method = 'Windows OCR'; Text = (Read-ImageOcr $Path); Pages = 1 }
        }
        { $_ -in '.txt', '.md', '.csv', '.eml', '.vtt', '.json', '.html', '.htm' } {
            return [pscustomobject]@{ Method = 'Plain text'; Text = (Get-Content -LiteralPath $Path -Raw -Encoding UTF8); Pages = $null }
        }
        default { return $null }
    }
}
#endregion

$location = Resolve-FolderLocation $FolderUrl
$target = $targets | Where-Object { $_.Host -eq $location.Host } | Select-Object -First 1
if (-not $target) {
    throw "BLOCKER: No approved read-only connection exists for $($location.Host). Ask IT / the platform owner for an onboarding app for that tenant. No documents were accessed."
}

Connect-Target $target
$headers = Get-RestHeaders "https://$($location.Host)"

Write-Step "Listing $($location.FolderPath)"
$files = @(Get-FolderFiles $location.SiteUrl $location.FolderPath $headers)
if ($files.Count -eq 0) { throw 'BLOCKER: The folder is empty or not readable with the onboarding app.' }

$null = New-Item -ItemType Directory -Path (Join-Path $OutputPath 'files') -Force
$manifest = [Collections.Generic.List[object]]::new()
$number = 0
foreach ($file in $files | Sort-Object ServerRelativeUrl) {
    $number++
    $id = 'F{0:D2}' -f $number
    $relative = $file.ServerRelativeUrl.Substring($location.FolderPath.Length).TrimStart('/')
    $localFile = Join-Path $OutputPath ("files\$id" + [IO.Path]::GetExtension($file.Name))
    $entry = [ordered]@{
        id = $id; name = $file.Name; relativePath = $relative; serverRelativeUrl = $file.ServerRelativeUrl
        sizeBytes = [long] $file.Length; created = $file.TimeCreated; modified = $file.TimeLastModified
        localCopy = $localFile; textFile = $null; method = $null; pages = $null; characters = 0; status = $null; note = $null
    }
    try {
        Write-Step "$id  $relative"
        $download = "$($location.SiteUrl)/_api/web/GetFileByServerRelativePath(decodedurl='$(ConvertTo-PathLiteral $file.ServerRelativeUrl)')/`$value"
        Invoke-WebRequest -UseBasicParsing -Method GET -Uri $download -Headers @{ Authorization = $headers.Authorization } -OutFile $localFile -TimeoutSec 120 -MaximumRedirection 0
        $extracted = Get-ExtractedText $localFile
        if (-not $extracted) {
            $entry.status = 'NotExtracted'
            $entry.note = 'File type has no local extractor. Treat as NOT reviewed.'
        }
        else {
            $textFile = "$localFile.txt"
            Set-Content -LiteralPath $textFile -Value $extracted.Text -Encoding UTF8
            $entry.textFile = $textFile
            $entry.method = $extracted.Method
            $entry.pages = $extracted.Pages
            $entry.characters = ([string] $extracted.Text).Trim().Length
            if ($entry.characters -eq 0) {
                $entry.status = 'NoTextFound'
                $entry.note = 'No text recovered. Treat as NOT reviewed.'
            }
            elseif ($extracted.Method -like 'Windows OCR*') {
                $entry.status = 'ExtractedByOcr'
                $entry.note = 'OCR text: verify names, numbers, and who said what against the original before relying on them.'
            }
            else { $entry.status = 'Extracted' }
        }
    }
    catch {
        $entry.status = 'Failed'
        $entry.note = "Treat as NOT reviewed: $($_.Exception.Message)"
    }
    $manifest.Add([pscustomobject] $entry)
}

$manifestPath = Join-Path $OutputPath 'manifest.json'
[pscustomobject]@{
    folderUrl = $FolderUrl; siteUrl = $location.SiteUrl; folderPath = $location.FolderPath
    retrievedAt = (Get-Date).ToString('o'); connection = $target.ConnectionName; files = $manifest
} | ConvertTo-Json -Depth 5 | Set-Content -LiteralPath $manifestPath -Encoding UTF8

Write-Host ''
$manifest | Format-Table id, status, characters, relativePath -AutoSize | Out-String -Width 200 | Write-Host
Write-Host "MANIFEST: $manifestPath"
Write-Host 'Client content is in this temporary folder. Do not copy it into a repository. Delete the folder after the intake record is written.'
if ($manifest | Where-Object { $_.status -in 'NotExtracted', 'NoTextFound', 'Failed' }) { exit 2 }
