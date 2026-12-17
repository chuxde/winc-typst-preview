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

function readText(board, type) {
    return ObjC.unwrap(board.stringForType($(type))) || '';
}

function toPNG(data) {
    if (!data || !data.length) throw Error('无法读取图片。');
    const bitmap = $.NSBitmapImageRep.imageRepWithData(data);
    if (!bitmap || !bitmap.pixelsWide) throw Error('不支持的图片格式。');
    return bitmap.representationUsingTypeProperties(4 /* NSBitmapImageFileTypePNG */, $({}));
}

function paste(board, root) {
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
        if (tabular || /\t|\r\x07/.test(text)) return typstTable(text);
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

function run() {
    ObjC.import('AppKit');
    return paste($.NSPasteboard.generalPasteboard, $.NSFileManager.defaultManager.currentDirectoryPath);
}
