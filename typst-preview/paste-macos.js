// JavaScript for Automation (JXA). Winc invokes run() through osascript.
// Keep table parsing independent of AppKit so it can be tested on any host.
function typstTable(input) {
    const text = input.replace(/\r\x07\r\x07/g, '\n').replace(/\r\x07/g, '\t')
                      .replace(/\r\n?/g, '\n');
    const lines = [];
    let width = 0, row = [], cell = '', quoted = false, closed = false;
    for (let i = 0; i <= text.length; i++) {
        const ch = text[i];
        if (quoted) {
            if (ch === undefined) throw Error('表格中有未闭合的引号。');
            if (ch !== '"') cell += ch;
            else if (text[i + 1] === '"') { cell += '"'; i++; }
            else { quoted = false; closed = true; }
        } else if (ch === '\t' || ch === '\n' || ch === undefined) {
            if (ch === undefined && text.endsWith('\n')) break;
            row.push(JSON.stringify(cell));
            cell = '';
            closed = false;
            if (row.length > 100) throw Error('表格超过 100 列。');
            if (ch === '\t') continue;
            if (!width) width = row.length;
            if (row.length !== width) throw Error('表格列数不一致，请重新复制矩形区域。');
            if ((lines.length + 1) * width > 10000) throw Error('表格过大，请分段粘贴。');
            lines.push('  ' + row.join(', ') + ',');
            row = [];
        } else if (closed) throw Error('表格引号后存在多余内容。');
        else if (ch === '"' && !cell) quoted = true;
        else cell += ch;
    }
    return '#table(\n  columns: ' + width + ',\n' + lines.join('\n') + '\n)';
}

// Parse only the table structure. Never load HTML, fetch URLs or run embedded code.
function htmlTable(html) {
    if (!html || html.length > 4000000 || !/<table\b/i.test(html)) return null;
    html = html.replace(/<!--[\s\S]*?-->/g, '').replace(/<(script|style)\b[^>]*>[\s\S]*?<\/\1>/gi, '');
    if ((html.match(/<table\b/gi) || []).length !== 1) return null;
    const table = /<table\b[^>]*>([\s\S]*?)<\/table>/i.exec(html);
    if (!table) return null;
    function span(attrs, name) {
        const found = new RegExp('\\s' + name + '\\s*=\\s*["\x27]?(\\d+)', 'i').exec(attrs);
        return found ? Number(found[1]) : 1;
    }
    function decode(raw) {
        const named = {amp:'&',lt:'<',gt:'>',quot:'"',apos:"'",nbsp:' ',ndash:'–',mdash:'—'};
        return raw.replace(/\s+/g,' ').replace(/<br\b[^>]*>/gi,'\n').replace(/<[^>]*>/g,'').trim()
            .replace(/&(#[xX][\da-fA-F]+|#\d+|\w+);/g, (s, key) => {
                if (key[0] !== '#') return Object.prototype.hasOwnProperty.call(named,key) ? named[key] : s;
                const n = Number(key.slice(1).replace(/^x/i,'0x'));
                return n > 0 && n <= 0x10ffff && !(n >= 0xd800 && n <= 0xdfff) ? String.fromCodePoint(n) : s;
            });
    }
    const rows = table[1].match(/<tr\b[^>]*>[\s\S]*?<\/tr>/gi) || [];
    const occupied = [], lines = [];
    let width = 0;
    for (let y = 0; y < rows.length; y++) {
        let x = 0, match;
        const cells = [], re = /<t[dh]\b([^>]*)>([\s\S]*?)<\/t[dh]>/gi;
        while ((match = re.exec(rows[y]))) {
            while (occupied[x] > y) x++;
            const w = span(match[1], 'colspan'), h = span(match[1], 'rowspan');
            if (!w || !h || x+w > 100 || y+h > rows.length || (x+w)*rows.length > 10000) return null;
            for (let k = x; k < x+w; k++) {
                if (occupied[k] > y) return null;
                occupied[k] = y+h;
            }
            const value = JSON.stringify(decode(match[2]));
            cells.push(w*h === 1 ? value : 'table.cell(colspan: '+w+', rowspan: '+h+', '+value+')');
            x += w;
        }
        if (!y) width = occupied.length;
        if (!width || occupied.length !== width || occupied.some(end => end <= y)) return null;
        if (cells.length) lines.push('  ' + cells.join(', ') + ',');
    }
    return width ? '#table(\n  columns: ' + width + ',\n' + lines.join('\n') + '\n)' : null;
}


function readText(board, type) {
    return ObjC.unwrap(board.stringForType($(type))) || '';
}

function toPNG(data) {
    if (!data || !data.length) throw Error('无法读取图片。');
    const bitmap = $.NSBitmapImageRep.imageRepWithData(data);
    if (!bitmap || !bitmap.pixelsWide) throw Error('不支持的图片格式。');
    return bitmap.representationUsingTypeProperties(4 /* NSBitmapImageFileTypePNG */, $({}));
}

function paste(board, root, normal) {
    let png;
    const file = readText(board, 'public.file-url');
    if (file) {
        if (!/^file:\/\/(localhost)?\//i.test(file) || Number(board.pasteboardItems.count) !== 1) {
            throw Error('请从 Finder 复制一张本地图片。');
        }
        const path = $.NSURL.URLWithString($(file)).path;
        if (!/\.(png|jpe?g|bmp|tiff?)$/i.test(ObjC.unwrap(path))) {
            throw Error('请复制 PNG、JPEG、BMP 或 TIFF 图片。');
        }
        png = toPNG($.NSData.dataWithContentsOfFile(path));
    } else {
        const tabular = readText(board, 'public.utf8-tab-separated-values-text') ||
                        readText(board, 'NeXT tabular text pasteboard type');
        const text = tabular || readText(board, 'public.utf8-plain-text');
        const html = readText(board, 'public.html');
        const merged = /\s(?:rowspan|colspan)\s*=/i.test(html);
        if (merged || (!tabular && !text.includes('\t'))) {
            const result = htmlTable(html);
            if (result && (!normal || merged || tabular || /<tr\b[^>]*>[\s\S]*<tr\b/i.test(html))) return result;
        }
        if (tabular || /\r\x07/.test(text)) return typstTable(text);
        if (text.includes('\t')) {
            const rows = text.replace(/[\r\n]+$/, '').split(/\r\n?|\n/);
            if (!normal || (rows.length > 1 && rows[0].split('\t').every(v => v.trim()))) {
                try { return typstTable(text); } catch (err) { if (!normal) throw err; }
            }
        }
        if (normal && text) return text;
        // Preserve the original PNG bytes, including transparency and colour profiles.
        png = board.dataForType($('public.png'));
        if (!png || !png.length) {
            let raw = board.dataForType($('public.tiff'));
            if (!raw || !raw.length) raw = board.dataForType($('public.jpeg'));
            if (!raw || !raw.length) throw Error('请复制图片或表格。普通文字请用 ⌘V。');
            png = toPNG(raw);
        }
    }
    if (!png || !png.length) throw Error('无法转换为 PNG。');
    const dir = root.stringByAppendingPathComponent('assets');
    if (!$.NSFileManager.defaultManager.createDirectoryAtPathWithIntermediateDirectoriesAttributesError(
        dir, true, $({}), null)) throw Error('无法创建 assets 目录。');
    const name = 'paste-' + ObjC.unwrap($.NSUUID.UUID.UUIDString) + '.png';
    if (!png.writeToFileAtomically(dir.stringByAppendingPathComponent(name), true)) {
        throw Error('无法写入 assets，请检查目录权限。');
    }
    return '#image("assets/' + name + '", width: 100%)';
}

function run(argv) {
    ObjC.import('AppKit');
    return paste($.NSPasteboard.generalPasteboard, $.NSFileManager.defaultManager.currentDirectoryPath, argv[0] === 'normal');
}
