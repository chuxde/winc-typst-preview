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
        console.log('Testing string representation');
        put('public.utf8-plain-text', '普通文本');
        let rejected = false;
        try { paste(board, root); } catch (e) { rejected = String(e).includes('普通文字'); }
        check(rejected, 'Plain text should fall back to normal paste');
        board.clearContents;
        console.log('Testing string representation');
        put('public.utf8-plain-text', '中文\t值\r\nA\t"multi\nline"\r\n');
        check(paste(board, root).includes('"A", "multi\\nline"'), 'TSV');
        board.clearContents;
        check(board.setDataForType(png, $('public.png')), 'Set PNG');
        console.log('Testing PNG');
        const image = paste(board, root);
        const name = image.split('"')[1];
        check(name.startsWith('assets/paste-'), 'Image path');
        const path = root.stringByAppendingPathComponent(name);
        check($.NSData.dataWithContentsOfFile(path).length > 0, 'PNG written');
        console.log('Testing string representation');
        put('public.utf8-tab-separated-values-text', '1\t2');
        check(paste(board, root).startsWith('#table('), 'Prefer tabular data');
        board.clearContents;
        console.log('Testing string representation');
        put('public.file-url', ObjC.unwrap($.NSURL.fileURLWithPath(path).absoluteString));
        check(paste(board, root) !== image, 'Finder file and unique name');
        board.clearContents;
        console.log('Testing TIFF');
        const tiff = $.NSBitmapImageRep.imageRepWithData(png).TIFFRepresentation;
        check(board.setDataForType(tiff, $('public.tiff')), 'Set TIFF');
        check(paste(board, root).startsWith('#image('), 'TIFF');
        return 'AppKit paste tests passed';
    } finally { board.releaseGlobally; }
}
