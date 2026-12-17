$ErrorActionPreference = 'Stop'

function Get-TypstLineEnding([string] $Text) {
    if ($Text.Contains("`r`n")) { return "`r`n" }
    return "`n"
}

function Skip-TypstBlockComment([string] $Text, [int] $Index) {
    $len = $Text.Length
    $depth = 1
    $i = $Index + 2
    while ($i -lt $len -and $depth -gt 0) {
        if ($i + 1 -lt $len -and $Text[$i] -eq '/' -and $Text[$i + 1] -eq '*') {
            $depth++
            $i += 2
        } elseif ($i + 1 -lt $len -and $Text[$i] -eq '*' -and $Text[$i + 1] -eq '/') {
            $depth--
            $i += 2
        } else {
            $i++
        }
    }
    return $i
}

function Skip-TypstLineComment([string] $Text, [int] $Index) {
    $nl = $Text.IndexOf("`n", $Index)
    if ($nl -lt 0) { return $Text.Length }
    return $nl
}

function Skip-TypstString([string] $Text, [int] $Index) {
    $len = $Text.Length
    $i = $Index + 1
    while ($i -lt $len) {
        if ($Text[$i] -eq '\') {
            $i += 2
            continue
        }
        if ($Text[$i] -eq '"') {
            return $i + 1
        }
        $i++
    }
    return $len
}

function Skip-TypstRaw([string] $Text, [int] $Index) {
    $len = $Text.Length
    $ticks = 0
    while ($Index + $ticks -lt $len -and $Text[$Index + $ticks] -eq '`') {
        $ticks++
    }
    if ($ticks -eq 2) { return $Index + 2 }
    $i = $Index + $ticks
    while ($i -lt $len) {
        if ($Text[$i] -eq '`') {
            $run = 0
            while ($i + $run -lt $len -and $Text[$i + $run] -eq '`') { $run++ }
            if ($ticks -eq 1 -or $run -ge $ticks) {
                return $i + $ticks
            }
            $i += $run
        } else {
            $i++
        }
    }
    return $len
}

function Skip-TypstMath([string] $Text, [int] $Index) {
    $len = $Text.Length
    $i = $Index + 1
    while ($i -lt $len) {
        $ch = $Text[$i]
        if ($ch -eq '\') {
            $i += 2
            continue
        }
        if ($ch -eq '"') {
            $i = Skip-TypstString $Text $i
            continue
        }
        if ($ch -eq '$') {
            return $i + 1
        }
        $i++
    }
    return $len
}

function Find-TypstMatchingDelimiter([string] $Text, [int] $Index, [char] $Open, [char] $Close, [bool] $InMarkup) {
    $len = $Text.Length
    $depth = 1
    $i = $Index + 1
    while ($i -lt $len -and $depth -gt 0) {
        $ch = $Text[$i]
        if ($InMarkup -and $ch -eq '\') {
            $i += 2
            continue
        }
        if ($i + 1 -lt $len -and $ch -eq '/' -and $Text[$i + 1] -eq '/') {
            $i = Skip-TypstLineComment $Text $i
            continue
        }
        if ($i + 1 -lt $len -and $ch -eq '/' -and $Text[$i + 1] -eq '*') {
            $i = Skip-TypstBlockComment $Text $i
            continue
        }
        if (!$InMarkup -and $ch -eq '"') {
            $i = Skip-TypstString $Text $i
            continue
        }
        if ($ch -eq '`') {
            $i = Skip-TypstRaw $Text $i
            continue
        }
        if ($InMarkup -and $ch -eq '$') {
            $i = Skip-TypstMath $Text $i
            continue
        }
        if ($ch -eq $Open) {
            $depth++
            $i++
        } elseif ($ch -eq $Close) {
            $depth--
            $i++
        } elseif (!$InMarkup -and $ch -eq '[') {
            $i = Find-TypstMatchingDelimiter $Text $i '[' ']' $true
        } else {
            $i++
        }
    }
    return $i
}

function Test-TypstCodeDocument([string] $Text) {
    $trimmed = $Text.Trim()
    if (!$trimmed.StartsWith('#{')) { return $false }
    $end = Find-TypstMatchingDelimiter $trimmed 1 '{' '}' $false
    return $end -eq $trimmed.Length
}

function Escape-UnmatchedBrackets([string] $Markup) {
    $len = $Markup.Length
    $sb = [Text.StringBuilder]::new($len)
    $openPositions = [Collections.Generic.List[int]]::new()
    $i = 0
    while ($i -lt $len) {
        $ch = $Markup[$i]
        if ($ch -eq '\' -and $i + 1 -lt $len) {
            [void]$sb.Append($Markup.Substring($i, 2))
            $i += 2
            continue
        }
        if ($i + 1 -lt $len -and $ch -eq '/' -and $Markup[$i + 1] -eq '/') {
            $end = Skip-TypstLineComment $Markup $i
            [void]$sb.Append($Markup.Substring($i, $end - $i))
            $i = $end
            continue
        }
        if ($i + 1 -lt $len -and $ch -eq '/' -and $Markup[$i + 1] -eq '*') {
            $end = Skip-TypstBlockComment $Markup $i
            [void]$sb.Append($Markup.Substring($i, $end - $i))
            $i = $end
            continue
        }
        if ($ch -eq '`') {
            $end = Skip-TypstRaw $Markup $i
            [void]$sb.Append($Markup.Substring($i, $end - $i))
            $i = $end
            continue
        }
        if ($ch -eq '$') {
            $end = Skip-TypstMath $Markup $i
            [void]$sb.Append($Markup.Substring($i, $end - $i))
            $i = $end
            continue
        }
        if ($ch -eq '[') {
            $openPositions.Add($sb.Length)
            [void]$sb.Append($ch)
            $i++
        } elseif ($ch -eq ']') {
            if ($openPositions.Count -gt 0) {
                $openPositions.RemoveAt($openPositions.Count - 1)
                [void]$sb.Append($ch)
            } else {
                [void]$sb.Append('\]')
            }
            $i++
        } else {
            [void]$sb.Append($ch)
            $i++
        }
    }
    for ($k = $openPositions.Count - 1; $k -ge 0; $k--) {
        [void]$sb.Insert($openPositions[$k], '\')
    }
    return $sb.ToString()
}

function Read-TypstCodeStatementEnd([string] $Text, [int] $Start) {
    $len = $Text.Length
    $i = $Start
    $paren = 0
    $brace = 0
    $bracket = 0
    $hadDelim = $false

    while ($i -lt $len) {
        $ch = $Text[$i]
        if ($i + 1 -lt $len -and $ch -eq '/' -and $Text[$i + 1] -eq '/') {
            if ($paren -eq 0 -and $brace -eq 0 -and $bracket -eq 0) { break }
            $i = Skip-TypstLineComment $Text $i
            continue
        }
        if ($i + 1 -lt $len -and $ch -eq '/' -and $Text[$i + 1] -eq '*') {
            $i = Skip-TypstBlockComment $Text $i
            continue
        }
        if ($ch -eq '"') {
            $i = Skip-TypstString $Text $i
            continue
        }
        if ($ch -eq '`') {
            $i = Skip-TypstRaw $Text $i
            continue
        }
        if ($ch -eq '(') {
            $paren++; $hadDelim = $true; $i++; continue
        }
        if ($ch -eq ')') {
            if ($paren -gt 0) { $paren-- }
            $i++; continue
        }
        if ($ch -eq '{') {
            $brace++; $hadDelim = $true; $i++; continue
        }
        if ($ch -eq '}') {
            if ($brace -gt 0) { $brace-- }
            $i++
            if ($paren -eq 0 -and $brace -eq 0 -and $bracket -eq 0) {
                # Check for continuation like `else`, `else if`, `.method`, `[content]`
                $j = $i
                while ($j -lt $len -and ($Text[$j] -eq ' ' -or $Text[$j] -eq "`t" -or $Text[$j] -eq "`n")) { $j++ }
                if ($j -lt $len -and $Text.Substring($j) -match '^else\b') {
                    $i = $j
                    continue
                }
            }
            continue
        }
        if ($ch -eq '[') {
            $end = Find-TypstMatchingDelimiter $Text $i '[' ']' $true
            $hadDelim = $true
            $i = $end
            continue
        }
        if ($paren -eq 0 -and $brace -eq 0 -and $bracket -eq 0) {
            if ($ch -eq ';') {
                return $i + 1
            }
            if ($ch -eq "`n") {
                # Check if previous non-space char implies line continuation (=, :, +, -, *, /, ,, =>)
                $prev = $i - 1
                while ($prev -ge $Start -and ($Text[$prev] -eq ' ' -or $Text[$prev] -eq "`t")) { $prev-- }
                $continues = $false
                if ($prev -ge $Start -and ($Text[$prev] -in @('=', ':', ',', '+', '-', '*', '/'))) {
                    $continues = $true
                } else {
                    # Or next non-space starts with else or .
                    $next = $i + 1
                    while ($next -lt $len -and ($Text[$next] -eq ' ' -or $Text[$next] -eq "`t")) { $next++ }
                    if ($next -lt $len -and ($Text[$next] -eq '.' -or $Text.Substring($next) -match '^else\b')) {
                        $continues = $true
                    }
                }
                if (!$continues) {
                    return $i
                }
            }
        }
        $i++
    }
    return $i
}

function Convert-InlineMarkupToCode([string] $Markup) {
    $len = $Markup.Length
    $sb = [Text.StringBuilder]::new($len)
    $i = 0
    while ($i -lt $len) {
        $ch = $Markup[$i]
        if ($ch -eq '\' -and $i + 1 -lt $len) {
            [void]$sb.Append($Markup.Substring($i, 2))
            $i += 2
            continue
        }
        if ($i + 1 -lt $len -and $ch -eq '/' -and $Markup[$i + 1] -eq '/') {
            $end = Skip-TypstLineComment $Markup $i
            [void]$sb.Append($Markup.Substring($i, $end - $i))
            $i = $end
            continue
        }
        if ($i + 1 -lt $len -and $ch -eq '/' -and $Markup[$i + 1] -eq '*') {
            $end = Skip-TypstBlockComment $Markup $i
            [void]$sb.Append($Markup.Substring($i, $end - $i))
            $i = $end
            continue
        }
        if ($ch -eq '`') {
            $end = Skip-TypstRaw $Markup $i
            [void]$sb.Append($Markup.Substring($i, $end - $i))
            $i = $end
            continue
        }
        if ($ch -eq '$') {
            $end = Skip-TypstMath $Markup $i
            [void]$sb.Append($Markup.Substring($i, $end - $i))
            $i = $end
            continue
        }
        if ($ch -eq '#' -and $i + 1 -lt $len -and $Markup[$i + 1] -notmatch '\s') {
            # Skip inline code expressions like #strong[...], #var, #func(...)
            $j = $i + 1
            if ($Markup[$j] -eq '(') { $j = Find-TypstMatchingDelimiter $Markup $j '(' ')' $false }
            elseif ($Markup[$j] -eq '{') { $j = Find-TypstMatchingDelimiter $Markup $j '{' '}' $false }
            elseif ($Markup[$j] -eq '[') { $j = Find-TypstMatchingDelimiter $Markup $j '[' ']' $true }
            else {
                while ($j -lt $len -and $Markup[$j] -match '[A-Za-z0-9_.-]') { $j++ }
                while ($j -lt $len -and ($Markup[$j] -eq '(' -or $Markup[$j] -eq '[')) {
                    if ($Markup[$j] -eq '(') { $j = Find-TypstMatchingDelimiter $Markup $j '(' ')' $false }
                    else { $j = Find-TypstMatchingDelimiter $Markup $j '[' ']' $true }
                }
            }
            [void]$sb.Append($Markup.Substring($i, $j - $i))
            $i = $j
            continue
        }
        if ($ch -eq '*' -or $ch -eq '_') {
            # For '_', require non-alphanumeric boundary before opening '_'
            $validOpen = $true
            if ($ch -eq '_' -and $i -gt 0 -and $Markup[$i - 1] -match '[A-Za-z0-9]') { $validOpen = $false }
            if ($validOpen -and $i + 1 -lt $len -and $Markup[$i + 1] -notmatch '\s' -and $Markup[$i + 1] -ne $ch) {
                $j = $i + 1
                $found = -1
                while ($j -lt $len) {
                    $c = $Markup[$j]
                    if ($c -eq '\' -and $j + 1 -lt $len) { $j += 2; continue }
                    if ($c -eq '`') { $j = Skip-TypstRaw $Markup $j; continue }
                    if ($c -eq '$') { $j = Skip-TypstMath $Markup $j; continue }
                    if ($c -eq "`n" -and $j + 1 -lt $len -and $Markup[$j + 1] -eq "`n") { break }
                    if ($c -eq $ch -and $Markup[$j - 1] -notmatch '\s') {
                        $validClose = $true
                        if ($ch -eq '_' -and $j + 1 -lt $len -and $Markup[$j + 1] -match '[A-Za-z0-9]') { $validClose = $false }
                        if ($validClose) { $found = $j; break }
                    }
                    $j++
                }
                if ($found -gt $i + 1) {
                    $inner = Convert-InlineMarkupToCode $Markup.Substring($i + 1, $found - $i - 1)
                    $fn = if ($ch -eq '*') { 'strong' } else { 'emph' }
                    [void]$sb.Append("#$fn[$inner]")
                    $i = $found + 1
                    continue
                }
            }
        }
        [void]$sb.Append($ch)
        $i++
    }
    return $sb.ToString()
}

function Convert-InlineCodeToMarkup([string] $Content) {
    $len = $Content.Length
    $sb = [Text.StringBuilder]::new($len)
    $i = 0
    while ($i -lt $len) {
        $ch = $Content[$i]
        if ($ch -eq '\' -and $i + 1 -lt $len) {
            [void]$sb.Append($Content.Substring($i, 2))
            $i += 2
            continue
        }
        if ($i + 1 -lt $len -and $ch -eq '/' -and $Content[$i + 1] -eq '/') {
            $end = Skip-TypstLineComment $Content $i
            [void]$sb.Append($Content.Substring($i, $end - $i))
            $i = $end
            continue
        }
        if ($i + 1 -lt $len -and $ch -eq '/' -and $Content[$i + 1] -eq '*') {
            $end = Skip-TypstBlockComment $Content $i
            [void]$sb.Append($Content.Substring($i, $end - $i))
            $i = $end
            continue
        }
        if ($ch -eq '`') {
            $end = Skip-TypstRaw $Content $i
            [void]$sb.Append($Content.Substring($i, $end - $i))
            $i = $end
            continue
        }
        if ($ch -eq '$') {
            $end = Skip-TypstMath $Content $i
            [void]$sb.Append($Content.Substring($i, $end - $i))
            $i = $end
            continue
        }
        if ($ch -eq '#') {
            $rest = $Content.Substring($i)
            if ($rest -match '^#(strong|emph)\[') {
                $fn = $Matches[1]
                $openIdx = $i + 1 + $fn.Length
                $closeEnd = Find-TypstMatchingDelimiter $Content $openIdx '[' ']' $true
                if ($closeEnd -gt $openIdx + 1 -and $Content[$closeEnd - 1] -eq ']') {
                    $inner = Convert-InlineCodeToMarkup $Content.Substring($openIdx + 1, $closeEnd - $openIdx - 2)
                    $mark = if ($fn -eq 'strong') { '*' } else { '_' }
                    [void]$sb.Append("$mark$inner$mark")
                    $i = $closeEnd
                    continue
                }
            }
        }
        [void]$sb.Append($ch)
        $i++
    }
    return $sb.ToString()
}

function Convert-TypstMarkupToCode([string] $Text) {
    $normalized = $Text.Replace("`r`n", "`n").Replace("`r", "`n")
    $len = $normalized.Length
    $items = [Collections.Generic.List[object]]::new()
    $markupBuf = [Text.StringBuilder]::new()

    function Flush-Markup {
        if ($markupBuf.Length -gt 0) {
            $raw = $markupBuf.ToString()
            $markupBuf.Clear() | Out-Null
            if ($raw.Trim().Length -gt 0) {
                $trimmed = $raw.Trim("`n")
                $items.Add(@{ kind = 'markup'; text = $trimmed })
            }
        }
    }

    $i = 0
    while ($i -lt $len) {
        $lineStart = $i
        $lineEnd = $normalized.IndexOf("`n", $i)
        if ($lineEnd -lt 0) { $lineEnd = $len }
        $line = $normalized.Substring($lineStart, $lineEnd - $lineStart)
        $trimmedLine = $line.TrimStart(' ', "`t")

        # Multi-line raw block ```...``` stays inside markup untouched
        if ($trimmedLine -match '^`{3,}') {
            $ws = $line.Length - $trimmedLine.Length
            $rEnd = Skip-TypstRaw $normalized ($lineStart + $ws)
            $nextNl = $normalized.IndexOf("`n", $rEnd)
            if ($nextNl -lt 0) { $nextNl = $len }
            [void]$markupBuf.Append($normalized.Substring($lineStart, $nextNl - $lineStart))
            if ($nextNl -lt $len) { [void]$markupBuf.Append("`n") }
            $i = if ($nextNl -lt $len) { $nextNl + 1 } else { $len }
            continue
        }

        # Multi-line math block $ ... $ stays inside markup untouched
        if ($trimmedLine.StartsWith('$')) {
            $ws = $line.Length - $trimmedLine.Length
            $mEnd = Skip-TypstMath $normalized ($lineStart + $ws)
            $nextNl = $normalized.IndexOf("`n", $mEnd)
            if ($nextNl -lt 0) { $nextNl = $len }
            [void]$markupBuf.Append($normalized.Substring($lineStart, $nextNl - $lineStart))
            if ($nextNl -lt $len) { [void]$markupBuf.Append("`n") }
            $i = if ($nextNl -lt $len) { $nextNl + 1 } else { $len }
            continue
        }

        # Standalone line comment
        if ($trimmedLine.StartsWith('//')) {
            Flush-Markup
            $items.Add(@{ kind = 'comment'; text = $trimmedLine.TrimEnd() })
            $i = if ($lineEnd -lt $len) { $lineEnd + 1 } else { $len }
            continue
        }

        # Standalone block comment
        if ($trimmedLine.StartsWith('/*')) {
            $ws = $line.Length - $trimmedLine.Length
            $cEnd = Skip-TypstBlockComment $normalized ($lineStart + $ws)
            $after = $cEnd
            while ($after -lt $len -and ($normalized[$after] -eq ' ' -or $normalized[$after] -eq "`t")) { $after++ }
            if ($after -eq $len -or $normalized[$after] -eq "`n") {
                Flush-Markup
                $items.Add(@{ kind = 'comment'; text = $normalized.Substring($lineStart + $ws, $cEnd - ($lineStart + $ws)) })
                $i = if ($after -lt $len) { $after + 1 } else { $len }
                continue
            }
        }

        # Standalone top-level heading (= Title)
        if ($trimmedLine -match '^(={1,6})\s+(.+)$') {
            Flush-Markup
            $level = $Matches[1].Length
            $headingBody = Escape-UnmatchedBrackets (Convert-InlineMarkupToCode $Matches[2].TrimEnd())
            $items.Add(@{ kind = 'code'; text = "heading(level: $level)[$headingBody]" })
            $i = if ($lineEnd -lt $len) { $lineEnd + 1 } else { $len }
            continue
        }

        # Standalone top-level # code statement or #{ ... } block
        if ($trimmedLine.StartsWith('#') -and $trimmedLine.Length -gt 1 -and $trimmedLine[1] -notmatch '\s') {
            $ws = $line.Length - $trimmedLine.Length
            $hashPos = $lineStart + $ws
            if ($normalized[$hashPos + 1] -eq '{') {
                $bEnd = Find-TypstMatchingDelimiter $normalized ($hashPos + 1) '{' '}' $false
                $after = $bEnd
                while ($after -lt $len -and ($normalized[$after] -eq ' ' -or $normalized[$after] -eq "`t")) { $after++ }
                if ($after -eq $len -or $normalized[$after] -eq "`n") {
                    Flush-Markup
                    $inner = $normalized.Substring($hashPos + 2, $bEnd - $hashPos - 3).Trim("`n")
                    if ($inner.Trim().Length -gt 0) {
                        $items.Add(@{ kind = 'code'; text = (Remove-CommonIndent $inner).TrimEnd() })
                    }
                    $i = if ($after -lt $len) { $after + 1 } else { $len }
                    continue
                }
            } else {
                $stmtEnd = Read-TypstCodeStatementEnd $normalized ($hashPos + 1)
                $after = $stmtEnd
                while ($after -lt $len -and ($normalized[$after] -eq ' ' -or $normalized[$after] -eq "`t")) { $after++ }
                $isStandalone = ($after -eq $len -or $normalized[$after] -eq "`n" -or
                    ($after + 1 -lt $len -and $normalized[$after] -eq '/' -and $normalized[$after + 1] -eq '/'))
                if ($isStandalone) {
                    $codeText = $normalized.Substring($hashPos + 1, $stmtEnd - ($hashPos + 1)).TrimEnd()
                    if ($codeText.EndsWith(';')) { $codeText = $codeText.Substring(0, $codeText.Length - 1).TrimEnd() }
                    # Keep trailing inline line comment with the statement
                    if ($after + 1 -lt $len -and $normalized[$after] -eq '/' -and $normalized[$after + 1] -eq '/') {
                        $cEnd = Skip-TypstLineComment $normalized $after
                        $codeText += $normalized.Substring($stmtEnd, $cEnd - $stmtEnd)
                        $after = $cEnd
                    }
                    # Only treat as standalone code statement if it's a keyword or call/assignment/block
                    if ($codeText -match '^(let|set|show|import|include|if|for|while|return|break|continue)\b' -or
                        $codeText -match '^[A-Za-z_][A-Za-z0-9_-]*(\.[A-Za-z_][A-Za-z0-9_-]*)*\s*[\(\[]' -or
                        $codeText.StartsWith('(')) {
                        Flush-Markup
                        $items.Add(@{ kind = 'code'; text = $codeText })
                        $i = if ($after -lt $len -and $normalized[$after] -eq "`n") { $after + 1 } else { $after }
                        continue
                    }
                }
            }
        }

        # Otherwise part of markup (skip raw blocks / math blocks safely across lines)
        [void]$markupBuf.Append($line)
        if ($lineEnd -lt $len) { [void]$markupBuf.Append("`n") }
        $i = if ($lineEnd -lt $len) { $lineEnd + 1 } else { $len }
    }

    Flush-Markup

    $outLines = [Collections.Generic.List[string]]::new()
    $outLines.Add('#{')
    foreach ($item in $items) {
        if ($item.kind -eq 'markup') {
            $safe = Escape-UnmatchedBrackets (Convert-InlineMarkupToCode $item.text)
            $outLines.Add('  [' + $safe + ']')
        } elseif ($item.kind -eq 'comment') {
            $cLines = $item.text -split "`n"
            foreach ($cl in $cLines) { $outLines.Add('  ' + $cl) }
        } else {
            $cLines = $item.text -split "`n"
            foreach ($cl in $cLines) {
                if ($cl.Length -eq 0) { $outLines.Add('') } else { $outLines.Add('  ' + $cl) }
            }
        }
    }
    $outLines.Add('}')
    return ($outLines -join "`n")
}

function Format-TypstCodeAsMarkup([string] $Stmt) {
    $s = $Stmt.Trim()
    if ($s.EndsWith(';')) { $s = $s.Substring(0, $s.Length - 1).TrimEnd() }
    if (!$s) { return '' }
    if ($s -match '(?s)^heading(?:\(\s*level\s*:\s*(\d+)\s*\))?\[(.*)\]$') {
        $level = if ($Matches[1]) { [int]$Matches[1] } else { 1 }
        if ($level -ge 1 -and $level -le 6) {
            $body = Convert-InlineCodeToMarkup $Matches[2]
            return ('=' * $level) + ' ' + $body
        }
    }
    if ($s -match '(?s)^(strong|emph)\[(.*)\]$') {
        $mark = if ($Matches[1] -eq 'strong') { '*' } else { '_' }
        return $mark + (Convert-InlineCodeToMarkup $Matches[2]) + $mark
    }
    if ($s.StartsWith('{')) { return '#' + $s }
    if ($s.StartsWith('(') -and (Find-TypstMatchingDelimiter $s 0 '(' ')' $false) -eq $s.Length) {
        return '#' + $s
    }
    if ($s -match '^(let|set|show|import|include|if|for|while|return|break|continue)\b') {
        return '#' + $s
    }
    if ($s -match '(?s)^[A-Za-z_][A-Za-z0-9_-]*(\.[A-Za-z_][A-Za-z0-9_-]*)*(\s*[\(\[].*)?$' -and
        $s -notmatch '(?m)^[A-Za-z_][A-Za-z0-9_-]*\s*[\+\-\*\/=<>!]') {
        return '#' + $s
    }
    return '#(' + $s + ')'
}

function Remove-CommonIndent([string] $Text) {
    $lines = $Text -split "`n"
    $dedented = foreach ($l in $lines) {
        if ($l.StartsWith('  ')) { $l.Substring(2) }
        elseif ($l.StartsWith("`t")) { $l.Substring(1) }
        else { $l }
    }
    return ($dedented -join "`n")
}

function Convert-TypstCodeToMarkup([string] $Text) {
    $normalized = $Text.Replace("`r`n", "`n").Replace("`r", "`n").Trim()
    if (!$normalized.StartsWith('#{')) { return $normalized }
    $end = Find-TypstMatchingDelimiter $normalized 1 '{' '}' $false
    if ($end -ne $normalized.Length) { return $normalized }

    $inner = $normalized.Substring(2, $normalized.Length - 3)
    if ($inner.StartsWith("`n")) { $inner = $inner.Substring(1) }
    if ($inner.EndsWith("`n")) { $inner = $inner.Substring(0, $inner.Length - 1) }

    $len = $inner.Length
    $out = [Collections.Generic.List[string]]::new()
    $i = 0

    while ($i -lt $len) {
        # Skip whitespace and semicolons
        while ($i -lt $len -and ($inner[$i] -in @(' ', "`t", "`n", ';'))) { $i++ }
        if ($i -ge $len) { break }

        # Line comment
        if ($i + 1 -lt $len -and $inner[$i] -eq '/' -and $inner[$i + 1] -eq '/') {
            $cEnd = Skip-TypstLineComment $inner $i
            $out.Add($inner.Substring($i, $cEnd - $i).TrimEnd())
            $i = $cEnd
            continue
        }

        # Block comment
        if ($i + 1 -lt $len -and $inner[$i] -eq '/' -and $inner[$i + 1] -eq '*') {
            $cEnd = Skip-TypstBlockComment $inner $i
            $out.Add((Remove-CommonIndent $inner.Substring($i, $cEnd - $i)))
            $i = $cEnd
            continue
        }

        # Content block [...]
        if ($inner[$i] -eq '[') {
            $bEnd = Find-TypstMatchingDelimiter $inner $i '[' ']' $true
            # Check if chained with . or operator on the same line
            $after = $bEnd
            while ($after -lt $len -and ($inner[$after] -eq ' ' -or $inner[$after] -eq "`t")) { $after++ }
            $isStandaloneContent = ($after -eq $len -or $inner[$after] -eq "`n" -or $inner[$after] -eq ';' -or
                ($after + 1 -lt $len -and $inner[$after] -eq '/' -and $inner[$after + 1] -eq '/'))
            if ($isStandaloneContent) {
                $content = Convert-InlineCodeToMarkup $inner.Substring($i + 1, $bEnd - $i - 2)
                $out.Add($content)
                $i = $bEnd
                continue
            }
        }

        # Code statement
        $stmtEnd = Read-TypstCodeStatementEnd $inner $i
        $stmt = Remove-CommonIndent ($inner.Substring($i, $stmtEnd - $i))
        $formatted = Format-TypstCodeAsMarkup $stmt
        if ($formatted) { $out.Add($formatted) }
        $i = $stmtEnd
    }

    return ($out -join "`n")
}

function Convert-TypstMode([string] $Text) {
    if (!$Text -or !$Text.Trim()) { return $Text }
    $hasBom = $Text[0] -eq [char]0xFEFF
    if ($hasBom) { $Text = $Text.Substring(1) }
    $eol = Get-TypstLineEnding $Text
    $hadTrailingNewline = $Text.EndsWith("`n")
    $result = if (Test-TypstCodeDocument $Text) {
        Convert-TypstCodeToMarkup $Text
    } else {
        Convert-TypstMarkupToCode $Text
    }
    if ($hadTrailingNewline -and !$result.EndsWith("`n")) {
        $result += "`n"
    }
    if ($eol -eq "`r`n") {
        $result = $result.Replace("`n", "`r`n")
    }
    if ($hasBom) { $result = [string][char]0xFEFF + $result }
    return $result
}

if ($MyInvocation.InvocationName -ne '.') {
    [Console]::InputEncoding = [Text.UTF8Encoding]::new($false)
    [Console]::OutputEncoding = [Text.UTF8Encoding]::new($false)
    try {
        $inputText = [Console]::In.ReadToEnd()
        [Console]::Write((Convert-TypstMode $inputText))
    } catch {
        [Console]::Error.WriteLine($_.Exception.Message)
        exit 1
    }
}
