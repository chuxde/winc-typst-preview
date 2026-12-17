// Executed with the plugin functions prepended, without the general pasteboard entry point.
function run(argv) {
    ObjC.import('AppKit');
    const root = $(argv[0]);
    const board = $.NSPasteboard.pasteboardWithUniqueName;
    function check(ok, label) { if (!ok) throw Error(label); }
    function put(type, value) {
        check(board.setStringForType($(value), $(type)), type);
    }
    const png = $.NSData.alloc.initWithBase64EncodedStringOptions(
        $('iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAQAAAC1HAwCAAAAC0lEQVR42mNk+A8AAQUBAScY42YAAAAASUVORK5CYII='), 0);
    try {
        board.clearContents;
        put('public.utf8-plain-text', '普通文本');
        let rejected = false;
        try { paste(board, root); } catch (e) { rejected = String(e).includes('普通文字'); }
        check(rejected, 'Plain text should fall back to normal paste');
        check(paste(board, root, true) === '普通文本', 'Plain text passthrough');
        board.clearContents;
        put('public.utf8-plain-text', '地区\t总计\t\n\t甲\t乙');
        put('public.html', '<table><tr><th rowspan="2">地区</th><th colspan=2>总计</th></tr>' +
            '<tr><td>甲</td><td>乙</td></tr></table>');
        const table = paste(board, root, true);
        check(table.includes('columns: 3') && table.includes('rowspan: 2') && table.includes('colspan: 2'), table);
        check(paste(board, root) === table, 'Same result through menu');
        board.clearContents;
        put('public.utf8-plain-text', '\tcode\n\tcode');
        check(paste(board, root, true) === '\tcode\n\tcode', 'Indented text');
        board.clearContents;
        put('public.utf8-plain-text', '中文\t值\r\nA\t"multi\nline"\r\n');
        check(paste(board, root).includes('"A", "multi\\nline"'), 'TSV');
        board.clearContents;
        check(board.setDataForType(png, $('public.png')), 'Set PNG');
        console.log('Testing PNG');
        const image = paste(board, root);
        const name = image.split('"')[1];
        check(name.startsWith('assets/paste-'), 'Image path');
        const path = root.stringByAppendingPathComponent(name);
        check($.NSData.dataWithContentsOfFile(path).isEqualToData(png), 'PNG preserved');
        put('public.utf8-tab-separated-values-text', '1\t2');
        check(paste(board, root).startsWith('#table('), 'Prefer tabular data');
        board.clearContents;
        put('public.file-url', ObjC.unwrap($.NSURL.fileURLWithPath(path).absoluteString));
        console.log('Finder', readText(board, 'public.file-url'), String(board.pasteboardItems.count));
        check(paste(board, root) !== image, 'Finder file and unique name');
        board.clearContents;
        console.log('Testing TIFF');
        const tiff = $.NSBitmapImageRep.imageRepWithData(png).TIFFRepresentation;
        check(board.setDataForType(tiff, $('public.tiff')), 'Set TIFF');
        check(paste(board, root).startsWith('#image('), 'TIFF');
        return 'AppKit paste tests passed';
    } finally { board.releaseGlobally; }
}
