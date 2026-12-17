$ErrorActionPreference = 'Stop'
. "$PSScriptRoot/../typst-preview/mode.ps1"

function Assert-Eq([string] $Actual, [string] $Expected, [string] $Label) {
    if ($Actual -ne $Expected) {
        throw "FAIL [$Label]`n--- EXPECTED ---`n$Expected`n--- ACTUAL ---`n$Actual"
    }
}

# 1. demo.typ round-trip
$demo = [IO.File]::ReadAllText("$PSScriptRoot/../examples/demo.typ", [Text.UTF8Encoding]::new($false))
$demoCode = Convert-TypstMode $demo
$expectedDemoCode = @"
#{
  set page(paper: "a5", margin: 18mm)
  set text(font: ("Libertinus Serif", "Microsoft YaHei"), size: 12pt)
  heading(level: 1)[Typst 预览]
  [修改公式后，点击预览按钮。

`$ sum_(k=1)^n k = (n(n+1))/2 `$]
}
"@
Assert-Eq $demoCode.Replace("`r`n", "`n") ($expectedDemoCode.Replace("`r`n", "`n") + "`n") 'demo.typ -> code'
$demoBack = Convert-TypstMode $demoCode
Assert-Eq $demoBack.Replace("`r`n", "`n") $demo.Replace("`r`n", "`n") 'demo.typ round-trip'

# 2. Multi-line code statement + inline markup #var + raw block + comments
$complex = @"
// Header comment
#let title = "Hello"
#table(
  columns: 2,
  [A], [B],
)
正文里的 #title 不应被拆出。

``````python
#set not_typst = 1
// also raw
``````

带孤立右括号 ] 与孤立左括号 [0, 1) 的文本
"@
$complexCode = Convert-TypstMode $complex
if (!$complexCode.StartsWith('#{') -or !$complexCode.Contains('let title = "Hello"') -or !$complexCode.Contains('table(')) {
    throw "Unexpected code output: $complexCode"
}
if (!$complexCode.Contains('正文里的 #title 不应被拆出。')) {
    throw "Inline #var was broken: $complexCode"
}
if (!$complexCode.Contains('#set not_typst = 1')) {
    throw "Raw block was modified: $complexCode"
}
if (!$complexCode.Contains('带孤立右括号 \] 与孤立左括号 \[0, 1) 的文本')) {
    throw "Unmatched brackets were not escaped: $complexCode"
}
$complexBack = Convert-TypstMode $complexCode
if (!$complexBack.Contains('#let title = "Hello"') -or !$complexBack.Contains('#table(') -or !$complexBack.Contains('#set not_typst = 1')) {
    throw "Complex round-trip failed: $complexBack"
}

# 3. Parenthesized expression #(1 + 2) round-trip (must not double-wrap)
$exprDoc = "#(1 + 2)`n正文"
$exprCode = Convert-TypstMode $exprDoc
Assert-Eq $exprCode "# {`n  (1 + 2)`n  [正文]`n}".Replace('# {', '#{') 'expr -> code'
Assert-Eq (Convert-TypstMode $exprCode) $exprDoc 'expr round-trip'

# 4. Flattening nested #{ ... } preserves indentation
$nested = @"
#{
  let a = 1
  let b = 2
}
正文
"@
$nestedCode = Convert-TypstMode $nested
$expectedNestedCode = @"
#{
  let a = 1
  let b = 2
  [正文]
}
"@
Assert-Eq $nestedCode.Replace("`r`n", "`n") $expectedNestedCode.Replace("`r`n", "`n") 'nested code block flatten'

# 5. Control flow (if/else) and show rule round-trip
$flow = @"
#show heading: it => {
  set text(blue)
  it
}
#if true {
  [开启]
} else {
  [关闭]
}
"@
$flowCode = Convert-TypstMode $flow
$flowBack = Convert-TypstMode $flowCode
Assert-Eq $flowBack.Replace("`r`n", "`n") $flow.Replace("`r`n", "`n") 'if/else + show rule round-trip'

# 6. User document sample: bold (*图书* <-> #strong[图书]), italic (_斜体_ <-> #emph[斜体]), headings, comments, show rule
$notice = @"
// winc-typst-document-v1
#import "winc-style-v2.typ": winc-report, section-break
#show: winc-report.with(
  title: [关于调整图书馆开放时间的通知],
  signer: [图书馆办公室],
)
= 一、开放时间
闭馆后，请将 *图书* 放入东门的 _自助_ 还书箱（变量 foo_bar 不变）。
#v(2em)
"@
$noticeCode = Convert-TypstMode $notice
if (!$noticeCode.Contains('heading(level: 1)[一、开放时间]') -or
    !$noticeCode.Contains('#strong[图书]') -or
    !$noticeCode.Contains('#emph[自助]') -or
    !$noticeCode.Contains('foo_bar')) {
    throw "Notice -> code failed: $noticeCode"
}
$noticeBack = Convert-TypstMode $noticeCode
Assert-Eq $noticeBack.Replace("`r`n", "`n") $notice.Replace("`r`n", "`n") 'notice round-trip'

# 7. Hand-written code mode -> markup mode (including expressions and semicolons)
$handCode = @"
#{
  let x = 1;
  1 + 2
  [= 标题
内容]
}
"@
$handMarkup = Convert-TypstMode $handCode
$expectedHandMarkup = @"
#let x = 1
#(1 + 2)
= 标题
内容
"@
Assert-Eq $handMarkup.Replace("`r`n", "`n") $expectedHandMarkup.Replace("`r`n", "`n") 'hand-written code -> markup'

# 4. CRLF preservation
$crlf = "#let a = 1`r`nHello`r`n"
$crlfCode = Convert-TypstMode $crlf
if (!$crlfCode.Contains("`r`n")) { throw 'CRLF lost' }
Assert-Eq (Convert-TypstMode $crlfCode) $crlf 'CRLF round-trip'

# 5. End-to-end stdin/stdout execution via powershell.exe
$psi = [Diagnostics.ProcessStartInfo]::new('powershell.exe', "-NoLogo -NoProfile -NonInteractive -File `"$PSScriptRoot\..\typst-preview\mode.ps1`"")
$psi.RedirectStandardInput = $true
$psi.RedirectStandardOutput = $true
$psi.RedirectStandardError = $true
$psi.UseShellExecute = $false
$psi.StandardOutputEncoding = [Text.UTF8Encoding]::new($false)
$proc = [Diagnostics.Process]::Start($psi)
$writer = [IO.StreamWriter]::new($proc.StandardInput.BaseStream, [Text.UTF8Encoding]::new($false))
$writer.Write($demo)
$writer.Close()
$stdout = $proc.StandardOutput.ReadToEnd()
$stderr = $proc.StandardError.ReadToEnd()
$proc.WaitForExit()
if ($proc.ExitCode -ne 0) { throw "Process failed: $stderr" }
Assert-Eq $stdout $demoCode 'CLI stdin/stdout'

'OK mode.ps1'
