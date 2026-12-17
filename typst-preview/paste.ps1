$ErrorActionPreference = 'Stop'
Add-Type -AssemblyName System.Windows.Forms
Add-Type -AssemblyName System.Drawing
Add-Type -AssemblyName Microsoft.VisualBasic

function ConvertTo-TypstTable([string] $Text) {
    # Word marks the ends of cells with CR BEL. Excel uses quoted TSV.
    $Text = $Text.Replace("`r`a`r`a", "`n").Replace("`r`a", "`t")
    $parser = New-Object Microsoft.VisualBasic.FileIO.TextFieldParser([IO.StringReader]::new($Text))
    $parser.SetDelimiters("`t")
    $parser.TrimWhiteSpace = $false
    $parser.HasFieldsEnclosedInQuotes = $true
    $lines = [Collections.Generic.List[string]]::new()
    $width = 0
    try {
        while (!$parser.EndOfData) {
            $row = $parser.ReadFields()
            if (!$width) { $width = $row.Length }
            if ($row.Length -ne $width) { throw '表格列数不一致，请重新复制矩形区域。' }
            if ($width -gt 100 -or ($lines.Count + 1) * $width -gt 10000) { throw '表格过大，请分段粘贴。' }
            $cells = foreach ($value in $row) {
                $escaped = $value.Replace('\','\\').Replace('"','\"').Replace("`r`n",'\n').Replace("`n",'\n').Replace("`r",'\n').Replace("`t",'\t')
                '"' + $escaped + '"'
            }
            $lines.Add('  ' + ($cells -join ', ') + ',')
        }
    } finally { $parser.Close() }
    if (!$width) { throw '未找到表格数据。' }
    "#table(`n  columns: $width,`n" + ($lines -join "`n") + "`n)"
}

function Save-TypstImage([Drawing.Image] $Image, [string] $Root) {
    if (!$Image) { throw '无法读取图片。' }
    $folder = [IO.Directory]::CreateDirectory([IO.Path]::Combine($Root,'assets'))
    $name = 'paste-' + [guid]::NewGuid().ToString('N') + '.png'
    $path = [IO.Path]::Combine($folder.FullName,$name)
    $stream = [IO.File]::Open($path,[IO.FileMode]::CreateNew,[IO.FileAccess]::Write)
    try {
        $Image.Save($stream,[Drawing.Imaging.ImageFormat]::Png)
    } finally { $stream.Dispose() }
    '#image("assets/' + $name + '", width: 100%)'
}

function ConvertFrom-TypstClipboard($Data, [string] $Root) {
    if (!$Data) { throw '剪贴板为空。' }
    $text = [string]$Data.GetData('UnicodeText')
    if (!$Data.GetDataPresent('FileDrop') -and ($text.Contains("`t") -or $text.Contains("`r`a") -or
        ($text.Length -and ($Data.GetDataPresent('Biff8') -or $Data.GetDataPresent('Biff12'))))) {
        return ConvertTo-TypstTable $text
    }
    $image = $null
    try {
        if ($Data.GetDataPresent('FileDrop')) {
            $files = $Data.GetData('FileDrop')
            if ($files.Length -ne 1 -or $files[0] -notmatch '\.(png|jpe?g|bmp)$') { throw '请复制一张 PNG、JPEG 或 BMP 图片。' }
            $image = [Drawing.Image]::FromFile($files[0])
        } elseif ($Data.GetDataPresent('PNG')) {
            $png = $Data.GetData('PNG')
            if ($png -is [IO.Stream]) {
                $png.Position = 0
                $image = [Drawing.Image]::FromStream($png)
            }
        }
        if (!$image -and $Data.GetDataPresent('Bitmap')) { $image = $Data.GetData('Bitmap') }
        if (!$image) { throw '请复制截图、图片或制表符分隔的表格。普通文字请用 Ctrl+V。' }
        Save-TypstImage $image $Root
    } finally { if ($image) { $image.Dispose() } }
}

if ($MyInvocation.InvocationName -ne '.') {
    [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
    try {
        $data = [Windows.Forms.Clipboard]::GetDataObject()
        [Console]::Write((ConvertFrom-TypstClipboard $data ([Environment]::CurrentDirectory)))
    } catch {
        [Console]::Error.WriteLine($_.Exception.Message)
        exit 1
    }
}
