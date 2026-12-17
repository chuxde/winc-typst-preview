$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../typst-preview/paste.ps1"
$root = [IO.Directory]::CreateDirectory([IO.Path]::Combine([IO.Path]::GetTempPath(), "表格 test " + [guid]::NewGuid())).FullName
$data = [Windows.Forms.DataObject]::new()
$data.SetText("名称`t代码`t城市`r`nA`t#panic(123)`t北京`r`n`"多行`n文本`"`t`tC:\a`r`n")
$data.SetImage([Drawing.Bitmap]::new(25,16))
$table = ConvertFrom-TypstClipboard $data $root
if (!$table.Contains('columns: 3') -or !$table.Contains('"多行\n文本", "", "C:\\a"')) { throw $table }
$data.SetData('HTML Format','<table><tr><th rowspan="2">地区</th><th colspan=2>总计 &amp; #</th></tr><tr><td>甲</td><td>乙</td></tr></table>')
$merged = ConvertFrom-TypstClipboard $data $root
if (!$merged.Contains('columns: 3') -or !$merged.Contains('rowspan: 2') -or !$merged.Contains('colspan: 2')) { throw $merged }
$quoted = ConvertTo-TypstTable "`"say `"`"hello`"`"`"`t`"A`tB`""
if (!$quoted.Contains('say \"hello\"')) { throw $quoted }
$word = ConvertTo-TypstTable "a`r`ab`r`a`r`ac`r`ad`r`a`r`a"
if (!$word.Contains('columns: 2')) { throw $word }
$data = [Windows.Forms.DataObject]::new()
$data.SetText('hello')
$rejected = $false
try { ConvertFrom-TypstClipboard $data $root } catch { $rejected = $true }
if (!$rejected) { throw 'plain text accepted' }
$data = [Windows.Forms.DataObject]::new()
$data.SetImage([Drawing.Bitmap]::new(25,16))
$img = ConvertFrom-TypstClipboard $data $root
$file = (Get-ChildItem "$root/assets" -Filter *.png)[0].FullName
$data = [Windows.Forms.DataObject]::new()
$data.SetData('FileDrop',[string[]]@($file))
$copy = ConvertFrom-TypstClipboard $data $root
if ($img -eq $copy) { throw 'overwritten image' }
[IO.File]::WriteAllText("$root/test.typ",(@($img,$table,$word,$merged,$quoted,$copy) -join "`n`n"))
if (Get-Command typst -ErrorAction SilentlyContinue) {
    typst compile "$root/test.typ" "$root/test.pdf"
    if ($LASTEXITCODE) { throw 'Typst compile failed' }
    Remove-Item -LiteralPath $root -Recurse -Force
    'OK (clipboard + typst compile)'
} else {
    Remove-Item -LiteralPath $root -Recurse -Force
    'OK (clipboard only; typst not in PATH)'
}
