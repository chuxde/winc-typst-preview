// Executed with typst-preview/mode-macos.js functions prepended.
function run() {
    function check(actual, expected, label) {
        if (actual !== expected) {
            throw Error('FAIL [' + label + ']\n--- EXPECTED ---\n' + expected + '\n--- ACTUAL ---\n' + actual);
        }
    }
    const demo = '#set page(paper: "a5", margin: 18mm)\n#set text(font: ("Libertinus Serif", "Microsoft YaHei"), size: 12pt)\n= Typst 预览\n修改公式后，点击预览按钮。\n\n$ sum_(k=1)^n k = (n(n+1))/2 $';
    const expectedCode = '#{\n  set page(paper: "a5", margin: 18mm)\n  set text(font: ("Libertinus Serif", "Microsoft YaHei"), size: 12pt)\n  heading(level: 1)[Typst 预览]\n  [修改公式后，点击预览按钮。\n\n$ sum_(k=1)^n k = (n(n+1))/2 $]\n}';
    const code = convertTypstMode(demo);
    check(code, expectedCode, 'demo -> code');
    check(convertTypstMode(code), demo, 'demo round-trip');

    const hand = '#{\n  let x = 1;\n  1 + 2\n  [= 标题\n内容]\n}';
    check(convertTypstMode(hand), '#let x = 1\n#(1 + 2)\n= 标题\n内容', 'hand code -> markup');

    const raw = '```python\n#set a = 1\n```\n普通 ] 文本与区间 [0, 1)';
    const rawCode = convertTypstMode(raw);
    if (!rawCode.includes('#set a = 1') || !rawCode.includes('普通 \\] 文本与区间 \\[0, 1)')) {
        throw Error('Raw/bracket handling failed: ' + rawCode);
    }

    const expr = '#(1 + 2)\n正文';
    check(convertTypstMode(convertTypstMode(expr)), expr, 'expr round-trip');

    const nested = '#{\n  let a = 1\n  let b = 2\n}\n正文';
    check(convertTypstMode(nested), '#{\n  let a = 1\n  let b = 2\n  [正文]\n}', 'nested flatten');

    const flow = '#show heading: it => {\n  set text(blue)\n  it\n}\n#if true {\n  [开启]\n} else {\n  [关闭]\n}';
    check(convertTypstMode(convertTypstMode(flow)), flow, 'if/else + show round-trip');

    const notice = '// winc-typst-document-v1\n#import "winc-style-v2.typ": winc-report\n= 一、开放时间\n闭馆后，请将 *图书* 放入 _自助_ 还书箱（foo_bar 不变）。\n#v(2em)';
    const noticeCode = convertTypstMode(notice);
    if (!noticeCode.includes('heading(level: 1)[一、开放时间]') ||
        !noticeCode.includes('#strong[图书]') ||
        !noticeCode.includes('#emph[自助]') ||
        !noticeCode.includes('foo_bar')) {
        throw Error('Notice -> code failed: ' + noticeCode);
    }
    check(convertTypstMode(noticeCode), notice, 'notice round-trip');

    return 'macOS mode tests passed';
}
