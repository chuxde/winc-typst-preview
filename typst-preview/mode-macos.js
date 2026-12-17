// JavaScript for Automation (JXA). Winc invokes run() through osascript.
// Keep Typst mode conversion independent of Foundation so it can be tested on any host.

function skipBlockComment(text, index) {
    const len = text.length;
    let depth = 1, i = index + 2;
    while (i < len && depth > 0) {
        if (text[i] === '/' && text[i + 1] === '*') { depth++; i += 2; }
        else if (text[i] === '*' && text[i + 1] === '/') { depth--; i += 2; }
        else { i++; }
    }
    return i;
}

function skipLineComment(text, index) {
    const nl = text.indexOf('\n', index);
    return nl < 0 ? text.length : nl;
}

function skipString(text, index) {
    const len = text.length;
    let i = index + 1;
    while (i < len) {
        if (text[i] === '\\') { i += 2; continue; }
        if (text[i] === '"') return i + 1;
        i++;
    }
    return len;
}

function skipRaw(text, index) {
    const len = text.length;
    let ticks = 0;
    while (index + ticks < len && text[index + ticks] === '`') ticks++;
    if (ticks === 2) return index + 2;
    let i = index + ticks;
    while (i < len) {
        if (text[i] === '`') {
            let run = 0;
            while (i + run < len && text[i + run] === '`') run++;
            if (ticks === 1 || run >= ticks) return i + ticks;
            i += run;
        } else {
            i++;
        }
    }
    return len;
}

function skipMath(text, index) {
    const len = text.length;
    let i = index + 1;
    while (i < len) {
        const ch = text[i];
        if (ch === '\\') { i += 2; continue; }
        if (ch === '"') { i = skipString(text, i); continue; }
        if (ch === '$') return i + 1;
        i++;
    }
    return len;
}

function findMatchingDelimiter(text, index, open, close, inMarkup) {
    const len = text.length;
    let depth = 1, i = index + 1;
    while (i < len && depth > 0) {
        const ch = text[i];
        if (inMarkup && ch === '\\') { i += 2; continue; }
        if (ch === '/' && text[i + 1] === '/') { i = skipLineComment(text, i); continue; }
        if (ch === '/' && text[i + 1] === '*') { i = skipBlockComment(text, i); continue; }
        if (!inMarkup && ch === '"') { i = skipString(text, i); continue; }
        if (ch === '`') { i = skipRaw(text, i); continue; }
        if (inMarkup && ch === '$') { i = skipMath(text, i); continue; }
        if (ch === open) { depth++; i++; }
        else if (ch === close) { depth--; i++; }
        else if (!inMarkup && ch === '[') { i = findMatchingDelimiter(text, i, '[', ']', true); }
        else { i++; }
    }
    return i;
}

function isCodeDocument(text) {
    const trimmed = text.trim();
    if (!trimmed.startsWith('#{')) return false;
    return findMatchingDelimiter(trimmed, 1, '{', '}', false) === trimmed.length;
}

function escapeUnmatchedBrackets(markup) {
    const len = markup.length;
    const chunks = [];
    const openIndices = [];
    let i = 0;
    while (i < len) {
        const ch = markup[i];
        if (ch === '\\' && i + 1 < len) { chunks.push(markup.slice(i, i + 2)); i += 2; continue; }
        if (ch === '/' && markup[i + 1] === '/') {
            const end = skipLineComment(markup, i);
            chunks.push(markup.slice(i, end)); i = end; continue;
        }
        if (ch === '/' && markup[i + 1] === '*') {
            const end = skipBlockComment(markup, i);
            chunks.push(markup.slice(i, end)); i = end; continue;
        }
        if (ch === '`') {
            const end = skipRaw(markup, i);
            chunks.push(markup.slice(i, end)); i = end; continue;
        }
        if (ch === '$') {
            const end = skipMath(markup, i);
            chunks.push(markup.slice(i, end)); i = end; continue;
        }
        if (ch === '[') { openIndices.push(chunks.length); chunks.push(ch); i++; }
        else if (ch === ']') {
            if (openIndices.length > 0) { openIndices.pop(); chunks.push(ch); }
            else { chunks.push('\\]'); }
            i++;
        } else {
            chunks.push(ch); i++;
        }
    }
    for (const idx of openIndices) chunks[idx] = '\\[';
    return chunks.join('');
}

function readCodeStatementEnd(text, start) {
    const len = text.length;
    let i = start, paren = 0, brace = 0;
    while (i < len) {
        const ch = text[i];
        if (ch === '/' && text[i + 1] === '/') {
            if (paren === 0 && brace === 0) break;
            i = skipLineComment(text, i); continue;
        }
        if (ch === '/' && text[i + 1] === '*') { i = skipBlockComment(text, i); continue; }
        if (ch === '"') { i = skipString(text, i); continue; }
        if (ch === '`') { i = skipRaw(text, i); continue; }
        if (ch === '(') { paren++; i++; continue; }
        if (ch === ')') { if (paren > 0) paren--; i++; continue; }
        if (ch === '{') { brace++; i++; continue; }
        if (ch === '}') {
            if (brace > 0) brace--;
            i++;
            if (paren === 0 && brace === 0) {
                let j = i;
                while (j < len && (text[j] === ' ' || text[j] === '\t' || text[j] === '\n')) j++;
                if (/^else\b/.test(text.slice(j))) { i = j; continue; }
            }
            continue;
        }
        if (ch === '[') { i = findMatchingDelimiter(text, i, '[', ']', true); continue; }
        if (paren === 0 && brace === 0) {
            if (ch === ';') return i + 1;
            if (ch === '\n') {
                let prev = i - 1;
                while (prev >= start && (text[prev] === ' ' || text[prev] === '\t')) prev--;
                let continues = prev >= start && '=:,+-*/'.includes(text[prev]);
                if (!continues) {
                    let next = i + 1;
                    while (next < len && (text[next] === ' ' || text[next] === '\t')) next++;
                    if (next < len && (text[next] === '.' || /^else\b/.test(text.slice(next)))) {
                        continues = true;
                    }
                }
                if (!continues) return i;
            }
        }
        i++;
    }
    return i;
}

function convertInlineMarkupToCode(markup) {
    const len = markup.length;
    let out = '', i = 0;
    while (i < len) {
        const ch = markup[i];
        if (ch === '\\' && i + 1 < len) { out += markup.slice(i, i + 2); i += 2; continue; }
        if (ch === '/' && markup[i + 1] === '/') {
            const end = skipLineComment(markup, i);
            out += markup.slice(i, end); i = end; continue;
        }
        if (ch === '/' && markup[i + 1] === '*') {
            const end = skipBlockComment(markup, i);
            out += markup.slice(i, end); i = end; continue;
        }
        if (ch === '`') {
            const end = skipRaw(markup, i);
            out += markup.slice(i, end); i = end; continue;
        }
        if (ch === '$') {
            const end = skipMath(markup, i);
            out += markup.slice(i, end); i = end; continue;
        }
        if (ch === '#' && i + 1 < len && !/\s/.test(markup[i + 1])) {
            let j = i + 1;
            if (markup[j] === '(') j = findMatchingDelimiter(markup, j, '(', ')', false);
            else if (markup[j] === '{') j = findMatchingDelimiter(markup, j, '{', '}', false);
            else if (markup[j] === '[') j = findMatchingDelimiter(markup, j, '[', ']', true);
            else {
                while (j < len && /[A-Za-z0-9_.-]/.test(markup[j])) j++;
                while (j < len && (markup[j] === '(' || markup[j] === '[')) {
                    j = markup[j] === '('
                        ? findMatchingDelimiter(markup, j, '(', ')', false)
                        : findMatchingDelimiter(markup, j, '[', ']', true);
                }
            }
            out += markup.slice(i, j);
            i = j;
            continue;
        }
        if (ch === '*' || ch === '_') {
            let validOpen = true;
            if (ch === '_' && i > 0 && /[A-Za-z0-9]/.test(markup[i - 1])) validOpen = false;
            if (validOpen && i + 1 < len && !/\s/.test(markup[i + 1]) && markup[i + 1] !== ch) {
                let j = i + 1, found = -1;
                while (j < len) {
                    const c = markup[j];
                    if (c === '\\' && j + 1 < len) { j += 2; continue; }
                    if (c === '`') { j = skipRaw(markup, j); continue; }
                    if (c === '$') { j = skipMath(markup, j); continue; }
                    if (c === '\n' && markup[j + 1] === '\n') break;
                    if (c === ch && !/\s/.test(markup[j - 1])) {
                        let validClose = true;
                        if (ch === '_' && j + 1 < len && /[A-Za-z0-9]/.test(markup[j + 1])) validClose = false;
                        if (validClose) { found = j; break; }
                    }
                    j++;
                }
                if (found > i + 1) {
                    const inner = convertInlineMarkupToCode(markup.slice(i + 1, found));
                    const fn = ch === '*' ? 'strong' : 'emph';
                    out += '#' + fn + '[' + inner + ']';
                    i = found + 1;
                    continue;
                }
            }
        }
        out += ch;
        i++;
    }
    return out;
}

function convertInlineCodeToMarkup(content) {
    const len = content.length;
    let out = '', i = 0;
    while (i < len) {
        const ch = content[i];
        if (ch === '\\' && i + 1 < len) { out += content.slice(i, i + 2); i += 2; continue; }
        if (ch === '/' && content[i + 1] === '/') {
            const end = skipLineComment(content, i);
            out += content.slice(i, end); i = end; continue;
        }
        if (ch === '/' && content[i + 1] === '*') {
            const end = skipBlockComment(content, i);
            out += content.slice(i, end); i = end; continue;
        }
        if (ch === '`') {
            const end = skipRaw(content, i);
            out += content.slice(i, end); i = end; continue;
        }
        if (ch === '$') {
            const end = skipMath(content, i);
            out += content.slice(i, end); i = end; continue;
        }
        if (ch === '#') {
            const m = /^#(strong|emph)\[/.exec(content.slice(i));
            if (m) {
                const fn = m[1];
                const openIdx = i + 1 + fn.length;
                const closeEnd = findMatchingDelimiter(content, openIdx, '[', ']', true);
                if (closeEnd > openIdx + 1 && content[closeEnd - 1] === ']') {
                    const inner = convertInlineCodeToMarkup(content.slice(openIdx + 1, closeEnd - 1));
                    const mark = fn === 'strong' ? '*' : '_';
                    out += mark + inner + mark;
                    i = closeEnd;
                    continue;
                }
            }
        }
        out += ch;
        i++;
    }
    return out;
}

function markupToCode(text) {
    const normalized = text.replace(/\r\n?/g, '\n');
    const len = normalized.length;
    const items = [];
    let markupBuf = '';

    function flushMarkup() {
        if (markupBuf.length > 0) {
            const raw = markupBuf;
            markupBuf = '';
            if (raw.trim().length > 0) {
                items.push({ kind: 'markup', text: raw.replace(/^\n+|\n+$/g, '') });
            }
        }
    }

    let i = 0;
    while (i < len) {
        const lineStart = i;
        let lineEnd = normalized.indexOf('\n', i);
        if (lineEnd < 0) lineEnd = len;
        const line = normalized.slice(lineStart, lineEnd);
        const trimmedLine = line.replace(/^[ \t]+/, '');
        const ws = line.length - trimmedLine.length;

        if (/^`{3,}/.test(trimmedLine)) {
            const rEnd = skipRaw(normalized, lineStart + ws);
            let nextNl = normalized.indexOf('\n', rEnd);
            if (nextNl < 0) nextNl = len;
            markupBuf += normalized.slice(lineStart, nextNl) + (nextNl < len ? '\n' : '');
            i = nextNl < len ? nextNl + 1 : len;
            continue;
        }

        if (trimmedLine.startsWith('$')) {
            const mEnd = skipMath(normalized, lineStart + ws);
            let nextNl = normalized.indexOf('\n', mEnd);
            if (nextNl < 0) nextNl = len;
            markupBuf += normalized.slice(lineStart, nextNl) + (nextNl < len ? '\n' : '');
            i = nextNl < len ? nextNl + 1 : len;
            continue;
        }

        if (trimmedLine.startsWith('//')) {
            flushMarkup();
            items.push({ kind: 'comment', text: trimmedLine.replace(/[ \t]+$/, '') });
            i = lineEnd < len ? lineEnd + 1 : len;
            continue;
        }

        if (trimmedLine.startsWith('/*')) {
            const cEnd = skipBlockComment(normalized, lineStart + ws);
            let after = cEnd;
            while (after < len && (normalized[after] === ' ' || normalized[after] === '\t')) after++;
            if (after === len || normalized[after] === '\n') {
                flushMarkup();
                items.push({ kind: 'comment', text: normalized.slice(lineStart + ws, cEnd) });
                i = after < len ? after + 1 : len;
                continue;
            }
        }

        const headingMatch = /^(={1,6})\s+(.+)$/.exec(trimmedLine);
        if (headingMatch) {
            flushMarkup();
            const level = headingMatch[1].length;
            const headingBody = escapeUnmatchedBrackets(convertInlineMarkupToCode(headingMatch[2].replace(/[ \t]+$/, '')));
            items.push({ kind: 'code', text: 'heading(level: ' + level + ')[' + headingBody + ']' });
            i = lineEnd < len ? lineEnd + 1 : len;
            continue;
        }

        if (trimmedLine.startsWith('#') && trimmedLine.length > 1 && !/\s/.test(trimmedLine[1])) {
            const hashPos = lineStart + ws;
            if (normalized[hashPos + 1] === '{') {
                const bEnd = findMatchingDelimiter(normalized, hashPos + 1, '{', '}', false);
                let after = bEnd;
                while (after < len && (normalized[after] === ' ' || normalized[after] === '\t')) after++;
                if (after === len || normalized[after] === '\n') {
                    flushMarkup();
                    const rawInner = normalized.slice(hashPos + 2, bEnd - 1).replace(/^\n+|\n+$/g, '');
                    if (rawInner.trim()) items.push({ kind: 'code', text: removeCommonIndent(rawInner).replace(/[ \t]+$/, '') });
                    i = after < len ? after + 1 : len;
                    continue;
                }
            } else {
                const stmtEnd = readCodeStatementEnd(normalized, hashPos + 1);
                let after = stmtEnd;
                while (after < len && (normalized[after] === ' ' || normalized[after] === '\t')) after++;
                const isStandalone = after === len || normalized[after] === '\n' ||
                    (normalized[after] === '/' && normalized[after + 1] === '/');
                if (isStandalone) {
                    let codeText = normalized.slice(hashPos + 1, stmtEnd).replace(/[ \t]+$/, '');
                    if (codeText.endsWith(';')) codeText = codeText.slice(0, -1).replace(/[ \t]+$/, '');
                    if (normalized[after] === '/' && normalized[after + 1] === '/') {
                        const cEnd = skipLineComment(normalized, after);
                        codeText += normalized.slice(stmtEnd, cEnd);
                        after = cEnd;
                    }
                    if (/^(let|set|show|import|include|if|for|while|return|break|continue)\b/.test(codeText) ||
                        /^[A-Za-z_][A-Za-z0-9_-]*(\.[A-Za-z_][A-Za-z0-9_-]*)*\s*[\(\[]/.test(codeText) ||
                        codeText.startsWith('(')) {
                        flushMarkup();
                        items.push({ kind: 'code', text: codeText });
                        i = (after < len && normalized[after] === '\n') ? after + 1 : after;
                        continue;
                    }
                }
            }
        }

        markupBuf += line + (lineEnd < len ? '\n' : '');
        i = lineEnd < len ? lineEnd + 1 : len;
    }

    flushMarkup();

    const outLines = ['#{'];
    for (const item of items) {
        if (item.kind === 'markup') {
            outLines.push('  [' + escapeUnmatchedBrackets(convertInlineMarkupToCode(item.text)) + ']');
        } else if (item.kind === 'comment') {
            for (const cl of item.text.split('\n')) outLines.push('  ' + cl);
        } else {
            for (const cl of item.text.split('\n')) {
                outLines.push(cl.length === 0 ? '' : '  ' + cl);
            }
        }
    }
    outLines.push('}');
    return outLines.join('\n');
}

function formatCodeAsMarkup(stmt) {
    let s = stmt.trim();
    if (s.endsWith(';')) s = s.slice(0, -1).replace(/[ \t]+$/, '');
    if (!s) return '';
    const hm = /^heading(?:\(\s*level\s*:\s*(\d+)\s*\))?\[([\s\S]*)\]$/.exec(s);
    if (hm) {
        const level = hm[1] ? Number(hm[1]) : 1;
        if (level >= 1 && level <= 6) {
            return '='.repeat(level) + ' ' + convertInlineCodeToMarkup(hm[2]);
        }
    }
    const im = /^(strong|emph)\[([\s\S]*)\]$/.exec(s);
    if (im) {
        const mark = im[1] === 'strong' ? '*' : '_';
        return mark + convertInlineCodeToMarkup(im[2]) + mark;
    }
    if (s.startsWith('{')) return '#' + s;
    if (s.startsWith('(') && findMatchingDelimiter(s, 0, '(', ')', false) === s.length) return '#' + s;
    if (/^(let|set|show|import|include|if|for|while|return|break|continue)\b/.test(s)) return '#' + s;
    if (/^[A-Za-z_][A-Za-z0-9_-]*(\.[A-Za-z_][A-Za-z0-9_-]*)*(\s*[\(\[][\s\S]*)?$/.test(s) &&
        !/^[A-Za-z_][A-Za-z0-9_-]*\s*[\+\-\*\/=<>!]/m.test(s)) {
        return '#' + s;
    }
    return '#(' + s + ')';
}

function removeCommonIndent(text) {
    return text.split('\n').map(l => {
        if (l.startsWith('  ')) return l.slice(2);
        if (l.startsWith('\t')) return l.slice(1);
        return l;
    }).join('\n');
}

function codeToMarkup(text) {
    const normalized = text.replace(/\r\n?/g, '\n').trim();
    if (!normalized.startsWith('#{')) return normalized;
    if (findMatchingDelimiter(normalized, 1, '{', '}', false) !== normalized.length) return normalized;

    let inner = normalized.slice(2, -1);
    if (inner.startsWith('\n')) inner = inner.slice(1);
    if (inner.endsWith('\n')) inner = inner.slice(0, -1);

    const len = inner.length;
    const out = [];
    let i = 0;

    while (i < len) {
        while (i < len && ' \t\n;'.includes(inner[i])) i++;
        if (i >= len) break;

        if (inner[i] === '/' && inner[i + 1] === '/') {
            const cEnd = skipLineComment(inner, i);
            out.push(inner.slice(i, cEnd).replace(/[ \t]+$/, ''));
            i = cEnd;
            continue;
        }

        if (inner[i] === '/' && inner[i + 1] === '*') {
            const cEnd = skipBlockComment(inner, i);
            out.push(removeCommonIndent(inner.slice(i, cEnd)));
            i = cEnd;
            continue;
        }

        if (inner[i] === '[') {
            const bEnd = findMatchingDelimiter(inner, i, '[', ']', true);
            let after = bEnd;
            while (after < len && (inner[after] === ' ' || inner[after] === '\t')) after++;
            const isStandalone = after === len || inner[after] === '\n' || inner[after] === ';' ||
                (inner[after] === '/' && inner[after + 1] === '/');
            if (isStandalone) {
                out.push(convertInlineCodeToMarkup(inner.slice(i + 1, bEnd - 1)));
                i = bEnd;
                continue;
            }
        }

        const stmtEnd = readCodeStatementEnd(inner, i);
        const stmt = removeCommonIndent(inner.slice(i, stmtEnd));
        const formatted = formatCodeAsMarkup(stmt);
        if (formatted) out.push(formatted);
        i = stmtEnd;
    }

    return out.join('\n');
}

function convertTypstMode(text) {
    if (!text || !text.trim()) return text;
    const hasBom = text.charCodeAt(0) === 0xFEFF;
    if (hasBom) text = text.slice(1);
    const isCRLF = text.includes('\r\n');
    const hadTrailingNewline = text.endsWith('\n');
    let result = isCodeDocument(text) ? codeToMarkup(text) : markupToCode(text);
    if (hadTrailingNewline && !result.endsWith('\n')) result += '\n';
    if (isCRLF) result = result.replace(/\n/g, '\r\n');
    if (hasBom) result = '\uFEFF' + result;
    return result;
}

function run() {
    ObjC.import('Foundation');
    ObjC.import('stdlib');
    const data = $.NSFileHandle.fileHandleWithStandardInput.readDataToEndOfFile;
    const input = ObjC.unwrap($.NSString.alloc.initWithDataEncoding(data, $.NSUTF8StringEncoding)) || '';
    const output = convertTypstMode(input);
    const outData = $(output).dataUsingEncoding($.NSUTF8StringEncoding);
    $.NSFileHandle.fileHandleWithStandardOutput.writeData(outData);
    $.exit(0);
}
