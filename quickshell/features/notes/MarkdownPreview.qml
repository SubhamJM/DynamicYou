pragma ComponentBehavior: Bound

import "../../components" as Ui
import QtQuick
import QtQuick.Controls
import QtQuick.Layouts
import Quickshell
import "../.."
import "../../modules/matusnip" as Matus

// Interactive native Material 3 Markdown & README previewer with multi-language
// syntax highlighting, collapsible <details>, GFM callouts, interactive task
// progress & TOC jump, clickable inline image lightbox, tables, and quotes.
Item {
    id: preview

    property string markdown: ""
    property string baseDir: ""
    property bool outlineOpen: false
    property bool lightboxOpen: false
    property string lightboxUrl: ""
    property string lightboxAlt: ""
    property string lightboxRawUrl: ""
    property var headingPositions: ({})
    signal toggleTaskLine(int lineIndex)
    signal copyRequested(string code)

    readonly property var blocks: parseBlocks(preview.markdown)
    readonly property var headings: {
        const list = [];
        for (let i = 0; i < blocks.length; i++) {
            const b = blocks[i];
            if (b.kind === "heading") list.push({ blockIndex: i, level: b.level, text: b.text });
        }
        return list;
    }
    readonly property var taskStats: {
        let total = 0, done = 0;
        for (let i = 0; i < blocks.length; i++) {
            const b = blocks[i];
            if (b.kind === "task") {
                total++;
                if (b.done) done++;
            }
        }
        return { total: total, done: done };
    }

    function openLightbox(resolvedUrl: string, alt: string, rawUrl: string): void {
        lightboxUrl = resolvedUrl;
        lightboxAlt = alt;
        lightboxRawUrl = rawUrl;
        lightboxOpen = true;
    }

    function closeLightbox(): void {
        lightboxOpen = false;
    }

    function jumpToBlock(blockIndex: int): void {
        const flick = scroller.contentItem;
        if (!flick) return;
        const pos = headingPositions[String(blockIndex)];
        if (pos === undefined) return;
        const targetY = Math.max(0, Math.min(Math.max(0, flick.contentHeight - flick.height), pos - 12));
        scrollJumpAnim.to = targetY;
        scrollJumpAnim.restart();
        outlineOpen = false;
    }

    NumberAnimation {
        id: scrollJumpAnim
        target: scroller.contentItem
        property: "contentY"
        duration: 240
        easing.type: Easing.OutCubic
    }

    function localImageUrl(path: string): string {
        return "file://" + path.split("/").map(part => encodeURIComponent(part)).join("/");
    }

    function resolveImageSource(raw: string): string {
        const s = String(raw || "").trim().replace(/^<|>$/g, "");
        if (s === "") return "";
        if (/^(https?|file|qrc|image):\/\//i.test(s)) return s;
        if (s.startsWith("~/")) {
            const home = Quickshell.env("HOME") || "";
            return localImageUrl(home + s.slice(1));
        }
        if (s.startsWith("/")) return localImageUrl(s);
        if (preview.baseDir !== "") {
            const joined = preview.baseDir.replace(/\/+$/, "") + "/" + s.replace(/^\.\//, "");
            try { return localImageUrl(decodeURI(joined)); } catch (_) { return localImageUrl(joined); }
        }
        return localImageUrl(s);
    }

    function escapeHtml(text: string): string {
        return String(text ?? "")
            .replace(/&/g, "&amp;")
            .replace(/</g, "&lt;")
            .replace(/>/g, "&gt;")
            .replace(/"/g, "&quot;");
    }

    function inlineHtml(raw: string): string {
        const codeChunks = [];
        let s = String(raw ?? "").replace(/`([^`]+)`/g, (_, code) => {
            const token = "\x00C" + codeChunks.length + "\x00";
            codeChunks.push(
                "<font face=\"JetBrainsMono Nerd Font\" color=\""
                + String(Theme.accent) + "\">" + escapeHtml(code) + "</font>"
            );
            return token;
        });
        s = escapeHtml(s);
        s = s.replace(/!\[([^\]]*)\]\(([^)\s]+)\)/g, (_, alt, url) => {
            return "<a href=\"" + url + "\">[" + (alt || "image") + "]</a>";
        });
        s = s.replace(/\[([^\]]+)\]\(([^)\s]+)\)/g, (_, label, url) => {
            return "<a href=\"" + url + "\">" + label + "</a>";
        });
        s = s.replace(/\*\*\*([^*]+)\*\*\*/g, "<b><i>$1</i></b>");
        s = s.replace(/\*\*([^*]+)\*\*/g, "<b>$1</b>");
        s = s.replace(/__([^_]+)__/g, "<b>$1</b>");
        s = s.replace(/(^|[^\*])\*([^*\n]+)\*/g, "$1<i>$2</i>");
        s = s.replace(/~~([^~]+)~~/g, "<s>$1</s>");
        s = s.replace(/\x00C(\d+)\x00/g, (_, i) => codeChunks[Number(i)] || "");
        return s;
    }

    // ---- Multi-language syntax highlighter (single-pass HTML-safe StyledText) ----
    function normalizeLang(lang: string): string {
        const l = String(lang || "").trim().toLowerCase();
        if (["rs", "rust"].includes(l)) return "rust";
        if (["py", "python", "python3"].includes(l)) return "python";
        if (["js", "javascript", "mjs", "cjs", "jsx"].includes(l)) return "js";
        if (["ts", "typescript", "tsx"].includes(l)) return "ts";
        if (["qml", "qt"].includes(l)) return "qml";
        if (["c", "h"].includes(l)) return "c";
        if (["cpp", "cc", "cxx", "hpp", "hxx", "c++"].includes(l)) return "cpp";
        if (["sh", "bash", "zsh", "shell", "console"].includes(l)) return "bash";
        if (["json", "jsonc"].includes(l)) return "json";
        if (["toml", "ini", "conf", "cfg"].includes(l)) return "toml";
        if (["yaml", "yml"].includes(l)) return "yaml";
        if (["html", "xml", "svg"].includes(l)) return "html";
        if (["css", "scss"].includes(l)) return "css";
        if (["sql"].includes(l)) return "sql";
        if (["diff", "patch"].includes(l)) return "diff";
        if (["go", "golang"].includes(l)) return "go";
        if (["lua"].includes(l)) return "lua";
        if (["nix"].includes(l)) return "nix";
        if (["elisp", "emacs-lisp", "lisp"].includes(l)) return "lisp";
        return l || "text";
    }

    function langDotColor(lang: string): color {
        switch (normalizeLang(lang)) {
        case "rust": return "#dea584";
        case "python": return "#5da9e9";
        case "js": return "#f1d65c";
        case "ts": return "#6ca4f1";
        case "qml": return "#59d185";
        case "c":
        case "cpp": return "#7fa6e8";
        case "bash": return "#9fd38f";
        case "json":
        case "toml":
        case "yaml": return "#d4a6f7";
        case "html":
        case "css": return "#f2966e";
        case "sql": return "#6fd3d3";
        case "diff": return "#8cd68c";
        case "go": return "#6dd3e8";
        case "lua": return "#8298e8";
        case "nix": return "#7cb4ea";
        default: return Theme.accent;
        }
    }

    function langKeywords(norm: string): var {
        switch (norm) {
        case "rust": return { kw: new Set(["fn","let","mut","pub","struct","enum","impl","trait","for","while","loop","if","else","match","return","use","mod","crate","super","self","Self","where","async","await","move","ref","const","static","type","unsafe","extern","as","in","dyn","break","continue"]), ty: new Set(["i8","i16","i32","i64","i128","isize","u8","u16","u32","u64","u128","usize","f32","f64","bool","char","str","String","Vec","Option","Result","Some","None","Ok","Err","Box","Arc","Rc","HashMap","HashSet","Path","PathBuf"]), lit: new Set(["true","false"]) };
        case "python": return { kw: new Set(["def","class","return","if","elif","else","for","while","in","not","and","or","is","import","from","as","with","try","except","finally","raise","pass","break","continue","lambda","yield","async","await","global","nonlocal","assert","del","match","case"]), ty: new Set(["int","float","str","bool","list","dict","set","tuple","bytes","object","Exception","Path","Any","Optional","List","Dict"]), lit: new Set(["True","False","None"]) };
        case "js":
        case "ts": return { kw: new Set(["function","const","let","var","return","if","else","for","while","do","switch","case","break","continue","default","try","catch","finally","throw","new","class","extends","super","this","import","export","from","as","async","await","of","in","typeof","instanceof","interface","type","enum","implements","readonly","public","private","protected"]), ty: new Set(["string","number","boolean","void","any","unknown","never","object","Promise","Array","Map","Set","RegExp","Date","JSON","Math","console"]), lit: new Set(["true","false","null","undefined","NaN","Infinity"]) };
        case "qml": return { kw: new Set(["import","pragma","property","readonly","required","signal","function","component","id","return","if","else","for","while","switch","case","break","continue","default","const","let","var","new","in","of","as","on","true","false"]), ty: new Set(["Item","Rectangle","Text","Image","Column","Row","ColumnLayout","RowLayout","StackLayout","GridLayout","Repeater","Loader","Component","Timer","Process","FileView","ScrollView","Flickable","MouseArea","HoverHandler","AbstractButton","ToolTip","DropArea","Shortcut","Connections","Shape","ShapePath","int","real","bool","string","color","url","void","var","alias","list","Theme","Quickshell"]), lit: new Set(["true","false","null","undefined"]) };
        case "c":
        case "cpp": return { kw: new Set(["if","else","for","while","do","switch","case","break","continue","return","struct","union","enum","typedef","const","static","extern","volatile","inline","sizeof","class","public","private","protected","namespace","template","typename","using","virtual","override","new","delete","try","catch","throw","auto","constexpr","noexcept","operator"]), ty: new Set(["void","char","short","int","long","float","double","signed","unsigned","bool","size_t","ssize_t","uint8_t","uint16_t","uint32_t","uint64_t","int32_t","int64_t","FILE","std","string","vector","map","unique_ptr","shared_ptr"]), lit: new Set(["true","false","NULL","nullptr"]) };
        case "bash": return { kw: new Set(["if","then","elif","else","fi","for","while","until","do","done","case","esac","in","function","return","exit","export","local","readonly","source","shift","set","unset","trap","eval","exec","echo","printf","read","cd","sudo","git","curl","pacman","yay","paru","systemctl","python3","qs","quickshell"]), ty: new Set([]), lit: new Set(["true","false"]) };
        case "go": return { kw: new Set(["func","var","const","type","struct","interface","package","import","return","if","else","for","range","switch","case","default","break","continue","defer","go","chan","select","map","fallthrough"]), ty: new Set(["string","int","int32","int64","uint","uint64","float32","float64","bool","byte","rune","error","any"]), lit: new Set(["true","false","nil","iota"]) };
        case "sql": return { kw: new Set(["SELECT","FROM","WHERE","INSERT","INTO","VALUES","UPDATE","SET","DELETE","CREATE","TABLE","DROP","ALTER","JOIN","INNER","LEFT","RIGHT","ON","GROUP","BY","ORDER","LIMIT","OFFSET","AS","AND","OR","NOT","DISTINCT","HAVING","UNION","INDEX","PRIMARY","KEY","FOREIGN","REFERENCES","select","from","where","insert","into","values","update","set","delete","create","table","drop","alter","join","inner","left","right","on","group","by","order","limit","as","and","or","not"]), ty: new Set(["INT","INTEGER","TEXT","VARCHAR","REAL","FLOAT","BOOLEAN","BOOL","BLOB","TIMESTAMP","int","text","varchar","boolean"]), lit: new Set(["NULL","null","TRUE","FALSE","true","false"]) };
        case "lua": return { kw: new Set(["local","function","end","if","then","elseif","else","for","while","repeat","until","do","in","return","break","and","or","not","require"]), ty: new Set(["string","table","math","io","os","pairs","ipairs"]), lit: new Set(["true","false","nil"]) };
        case "nix": return { kw: new Set(["let","in","with","rec","inherit","if","then","else","assert","import","builtins"]), ty: new Set(["pkgs","lib","config","options","stdenv"]), lit: new Set(["true","false","null"]) };
        case "lisp": return { kw: new Set(["defun","defvar","defcustom","defgroup","setq","let","let*","lambda","if","when","unless","cond","progn","use-package","require","provide","add-hook","interactive","mapcar"]), ty: new Set([]), lit: new Set(["t","nil"]) };
        default: return { kw: new Set(["if","else","for","while","return","function","def","fn","const","let","var","import","from","class","struct","true","false","null"]), ty: new Set([]), lit: new Set(["true","false","null","None","nil"]) };
        }
    }

    function preserveSpaces(esc: string): string {
        return esc.replace(/  /g, "&nbsp;&nbsp;").replace(/^ /gm, "&nbsp;");
    }

    function colorSpan(colorHex: string, raw: string, italic = false): string {
        const esc = preserveSpaces(escapeHtml(raw));
        const body = "<font color=\"" + colorHex + "\">" + esc + "</font>";
        return italic ? "<i>" + body + "</i>" : body;
    }

    function highlightCode(code: string, rawLang: string, allowItalic = true): string {
        const norm = normalizeLang(rawLang);
        const src = String(code ?? "");
        if (src === "") return "";

        const C_KW = "#c792ea";
        const C_TY = "#82aaff";
        const C_STR = "#c3e88d";
        const C_NUM = "#f78c6c";
        const C_FN = "#89ddff";
        const C_CMT = "#748094";
        const C_META = "#ffcb6b";
        const C_DEL = "#f38ba8";
        const C_KEY = "#89dceb";

        if (norm === "diff") {
            return src.split("\n").map(line => {
                if (line.startsWith("+++") || line.startsWith("---")) return colorSpan(C_META, line);
                if (line.startsWith("@@")) return colorSpan(C_FN, line);
                if (line.startsWith("+")) return colorSpan(C_STR, line);
                if (line.startsWith("-")) return colorSpan(C_DEL, line);
                return preserveSpaces(escapeHtml(line));
            }).join("\n");
        }

        if (norm === "html") {
            return src.replace(/(<!--[\s\S]*?-->)|(<\/?[A-Za-z][A-Za-z0-9:_-]*)|(\/?>)|([A-Za-z_:][A-Za-z0-9_.:-]*)(=)|("[^"]*"|'[^']*')|([^<>"'=]+)/g,
                (m, cmt, tag, close, attr, eq, str) => {
                    if (cmt) return colorSpan(C_CMT, cmt, allowItalic);
                    if (tag) return colorSpan(C_DEL, tag);
                    if (close) return colorSpan(C_DEL, close);
                    if (attr) return colorSpan(C_META, attr) + escapeHtml(eq);
                    if (str) return colorSpan(C_STR, str);
                    return preserveSpaces(escapeHtml(m));
                });
        }

        if (norm === "json" || norm === "toml" || norm === "yaml") {
            const hashCmt = norm !== "json";
            return src.split("\n").map(line => {
                if (hashCmt && /^\s*#/.test(line)) return colorSpan(C_CMT, line, allowItalic);
                if (norm === "toml" && /^\s*\[[^\]]+\]\s*$/.test(line)) return colorSpan(C_TY, line);
                const re = hashCmt
                    ? /("[^"\\]*(?:\\.[^"\\]*)*"|'[^']*')|(#[^\n]*)|(\b(?:true|false|null)\b)|(\b\d+(?:\.\d+)?\b)|(^[\s-]*[A-Za-z_][A-Za-z0-9_.-]*(?=\s*[:=]))/g
                    : /("[^"\\]*(?:\\.[^"\\]*)*")(\s*:)?|(\b(?:true|false|null)\b)|(-?\b\d+(?:\.\d+)?(?:[eE][+-]?\d+)?\b)/g;
                let lineOut = "";
                let li = 0;
                let mm;
                while ((mm = re.exec(line)) !== null) {
                    if (mm.index > li) lineOut += preserveSpaces(escapeHtml(line.slice(li, mm.index)));
                    if (norm === "json") {
                        if (mm[1] && mm[2]) lineOut += colorSpan(C_KEY, mm[1]) + escapeHtml(mm[2]);
                        else if (mm[1]) lineOut += colorSpan(C_STR, mm[1]);
                        else if (mm[3] || mm[4]) lineOut += colorSpan(C_NUM, mm[0]);
                        else lineOut += preserveSpaces(escapeHtml(mm[0]));
                    } else {
                        if (mm[2]) lineOut += colorSpan(C_CMT, mm[2], allowItalic);
                        else if (mm[5]) lineOut += colorSpan(C_KEY, mm[5]);
                        else if (mm[1]) lineOut += colorSpan(C_STR, mm[1]);
                        else if (mm[3] || mm[4]) lineOut += colorSpan(C_NUM, mm[0]);
                        else lineOut += preserveSpaces(escapeHtml(mm[0]));
                    }
                    li = re.lastIndex;
                }
                if (li < line.length) lineOut += preserveSpaces(escapeHtml(line.slice(li)));
                return lineOut;
            }).join("\n");
        }

        if (norm === "css") {
            return src.replace(/(\/\*[\s\S]*?\*\/)|("[^"]*"|'[^']*')|([.#][A-Za-z_][\w-]*)|(--[A-Za-z0-9-]+|\b[a-z-]+(?=\s*:))|(-?\d+(?:\.\d+)?(?:px|em|rem|%|deg|ms|s)?\b)|(#[0-9a-fA-F]{3,8}\b)/g,
                (m, cmt, str, sel, prop, num, hex) => {
                    if (cmt) return colorSpan(C_CMT, cmt, allowItalic);
                    if (str) return colorSpan(C_STR, str);
                    if (sel) return colorSpan(C_META, sel);
                    if (prop) return colorSpan(C_FN, prop);
                    if (hex) return colorSpan(C_NUM, hex);
                    if (num) return colorSpan(C_NUM, num);
                    return preserveSpaces(escapeHtml(m));
                });
        }

        // Plain numbered capture groups (100% compatible with Qt 6 QJSEngine V4):
        // 1: comment  2: meta/decorator/shebang/var  3: string  4: number  5: ident
        const sets = langKeywords(norm);
        const isHashLang = ["python", "bash"].includes(norm);
        const isSql = norm === "sql";
        const isLua = norm === "lua";
        const isLisp = norm === "lisp";
        const isBash = norm === "bash";
        const isRust = norm === "rust";

        const cmtPat = isHashLang ? "(?!\\s*\\[)#[^\\n]*" : isSql || isLua ? "--[^\\n]*" : isLisp ? ";[^\\n]*" : "\\/\\/[^\\n]*|\\/\\*[\\s\\S]*?\\*\\/";
        const metaPat = (norm === "c" || norm === "cpp") ? "^[\\t ]*#\\s*[a-z]+"
            : isRust ? "#\\!?\\[[^\\]]*\\]"
            : norm === "python" ? "@[A-Za-z_][\\w.]*"
            : isBash ? "^#![^\\n]*|\\$\\{?[A-Za-z_0-9@?*#]+\\}?"
            : "__never_meta__";

        const tokenRe = new RegExp(
            "(" + (isBash ? "^#![^\\n]*|" : "") + (isRust ? "" : cmtPat) + (isRust ? "\\/\\/[^\\n]*|\\/\\*[\\s\\S]*?\\*\\/" : "") + ")"
            + "|(" + metaPat + ")"
            + "|(\"(?:\\\\.|[^\"\\\\])*\"|'(?:\\\\.|[^'\\\\])*'|`(?:\\\\.|[^`\\\\])*`)"
            + "|(\\b0[xXbBoO][0-9a-fA-F_]+\\b|\\b\\d+(?:\\.\\d+)?(?:[eE][+-]?\\d+)?\\b)"
            + "|([A-Za-z_][A-Za-z0-9_]*!?)",
            "gm"
        );

        let out = "";
        let last = 0;
        let match;
        while ((match = tokenRe.exec(src)) !== null) {
            if (match.index > last) out += preserveSpaces(escapeHtml(src.slice(last, match.index)));
            const tok = match[0];
            if (match[1]) {
                out += isBash && tok.startsWith("#!") ? colorSpan(C_META, tok) : colorSpan(C_CMT, tok, allowItalic);
            } else if (match[2]) {
                out += colorSpan(C_META, tok);
            } else if (match[3]) {
                out += colorSpan(C_STR, tok);
            } else if (match[4]) {
                out += colorSpan(C_NUM, tok);
            } else if (match[5]) {
                const nextChar = src[tokenRe.lastIndex] || "";
                const base = tok.endsWith("!") ? tok.slice(0, -1) : tok;
                if (isRust && tok.endsWith("!")) out += colorSpan(C_META, tok);
                else if (sets.kw.has(base)) out += colorSpan(C_KW, tok);
                else if (sets.lit.has(base)) out += colorSpan(C_NUM, tok);
                else if (sets.ty.has(base)) out += colorSpan(C_TY, tok);
                else if (nextChar === "(") out += colorSpan(C_FN, tok);
                else out += escapeHtml(tok);
            } else {
                out += preserveSpaces(escapeHtml(tok));
            }
            last = tokenRe.lastIndex;
            if (tok.length === 0) tokenRe.lastIndex++;
        }
        if (last < src.length) out += preserveSpaces(escapeHtml(src.slice(last)));
        return out;
    }

    // Live color-only Markdown highlighter for the raw Write TextArea.
    // STRICTLY emits only <font color="..."> (no <b>, <i>, or font-family changes)
    // so glyph advance widths match TextEdit.PlainText subpixel-for-subpixel.
    // Uses an independent high-contrast dark syntax palette so markup stays
    // unmistakable even when the active desktop theme accent is monochrome/pale.
    function highlightInlineMd(raw: string, baseColor = ""): string {
        const C_PUNCT = "#7b879e";
        const C_CODE = "#f9e2af";
        const C_LINK_LBL = "#89dceb";
        const C_URL = "#89b4fa";
        const C_IMG_ALT = "#a6e3a1";
        const C_BOLD = "#fab387";
        const C_ITAL = "#cba6f7";
        const C_BOLD_ITAL = "#f38ba8";
        const C_STRIKE = "#7f8a9e";
        const C_PIPE = "#89dceb";
        const C_TAG = "#f38ba8";

        // 1: inline code  2: image  3: link  4: bold-italic  5: bold  6: strike  7: italic  8: html tag  9: table pipe
        const re = /(`[^`\n]+`)|(!\[[^\]]*\]\([^)\n]+\))|(\[[^\]]+\]\([^)\n]+\))|(\*\*\*[^*\n]+\*\*\*)|(\*\*[^*\n]+\*\*)|(~~[^~\n]+~~)|(\*(?!\s)(?:[^*\n]*[^\s*\n])?\*)|(<\/?[A-Za-z][A-Za-z0-9-]*\s*\/?>)|(\|)/g;
        let out = "";
        let last = 0;
        let m;
        const plain = txt => baseColor !== "" ? colorSpan(baseColor, txt, false) : preserveSpaces(escapeHtml(txt));
        while ((m = re.exec(raw)) !== null) {
            if (m.index > last) out += plain(raw.slice(last, m.index));
            const tok = m[0];
            if (m[1]) {
                out += colorSpan(C_CODE, tok, false);
            } else if (m[2]) {
                const im = /^(!\[)([^\]]*)(\]\()([^)]+)(\))$/.exec(tok);
                if (im) {
                    out += colorSpan(C_PUNCT, im[1], false)
                        + colorSpan(C_IMG_ALT, im[2], false)
                        + colorSpan(C_PUNCT, im[3], false)
                        + colorSpan(C_URL, im[4], false)
                        + colorSpan(C_PUNCT, im[5], false);
                } else out += colorSpan(C_URL, tok, false);
            } else if (m[3]) {
                const lm = /^(\[)([^\]]+)(\]\()([^)]+)(\))$/.exec(tok);
                if (lm) {
                    out += colorSpan(C_PUNCT, lm[1], false)
                        + colorSpan(C_LINK_LBL, lm[2], false)
                        + colorSpan(C_PUNCT, lm[3], false)
                        + colorSpan(C_URL, lm[4], false)
                        + colorSpan(C_PUNCT, lm[5], false);
                } else out += colorSpan(C_URL, tok, false);
            } else if (m[4]) {
                out += colorSpan(C_PUNCT, "***", false)
                    + colorSpan(C_BOLD_ITAL, tok.slice(3, -3), false)
                    + colorSpan(C_PUNCT, "***", false);
            } else if (m[5]) {
                out += colorSpan(C_PUNCT, "**", false)
                    + colorSpan(C_BOLD, tok.slice(2, -2), false)
                    + colorSpan(C_PUNCT, "**", false);
            } else if (m[6]) {
                out += colorSpan(C_PUNCT, "~~", false)
                    + colorSpan(C_STRIKE, tok.slice(2, -2), false)
                    + colorSpan(C_PUNCT, "~~", false);
            } else if (m[7]) {
                out += colorSpan(C_PUNCT, "*", false)
                    + colorSpan(C_ITAL, tok.slice(1, -1), false)
                    + colorSpan(C_PUNCT, "*", false);
            } else if (m[8]) {
                out += colorSpan(C_TAG, tok, false);
            } else if (m[9]) {
                out += colorSpan(C_PIPE, tok, false);
            } else {
                out += plain(tok);
            }
            last = re.lastIndex;
        }
        if (last < raw.length) out += plain(raw.slice(last));
        return out;
    }

    function highlightMarkdownSource(src: string): string {
        const text = String(src ?? "");
        if (text === "") return "";
        const C_H1 = "#f38ba8";
        const C_H2 = "#fab387";
        const C_H3 = "#f9e2af";
        const C_H4 = "#89dceb";
        const C_LIST = "#89dceb";
        const C_PUNCT = "#7b879e";
        const C_DONE = "#a6e3a1";
        const C_TODO = "#89b4fa";
        const C_FENCE = "#f9e2af";
        const C_QUOTE_BAR = "#cba6f7";
        const C_QUOTE = "#b8c3d6";

        const lines = text.split("\n");
        const out = [];
        let inFence = false;
        let fenceLang = "";
        let fenceBuf = [];

        const flushFence = () => {
            if (fenceBuf.length > 0) {
                const highlighted = highlightCode(fenceBuf.join("\n"), fenceLang, false);
                const splitH = highlighted.split("\n");
                for (let k = 0; k < splitH.length; k++) out.push(splitH[k]);
                fenceBuf = [];
            }
        };

        for (let i = 0; i < lines.length; i++) {
            const line = lines[i];
            const fenceM = /^(\s*```)([^\s`]*)(.*)$/.exec(line);
            if (fenceM) {
                if (!inFence) {
                    inFence = true;
                    fenceLang = fenceM[2] || "";
                    out.push(colorSpan(C_PUNCT, fenceM[1], false) + colorSpan(C_FENCE, fenceM[2] + fenceM[3], false));
                } else {
                    flushFence();
                    inFence = false;
                    fenceLang = "";
                    out.push(colorSpan(C_PUNCT, line, false));
                }
                continue;
            }
            if (inFence) {
                fenceBuf.push(line);
                continue;
            }

            // Headings (distinct color by level)
            const hM = /^(#{1,6})(\s+)(.*)$/.exec(line);
            if (hM) {
                const lv = hM[1].length;
                const hCol = lv === 1 ? C_H1 : lv === 2 ? C_H2 : lv === 3 ? C_H3 : C_H4;
                out.push(colorSpan(C_PUNCT, hM[1], false) + preserveSpaces(escapeHtml(hM[2])) + colorSpan(hCol, hM[3], false));
                continue;
            }
            // Horizontal rule or GFM table separator
            if (/^\s*(\*{3,}|-{3,}|_{3,})\s*$/.test(line) || /^\s*\|?[\s:|-]+\|[\s:|-]*$/.test(line)) {
                out.push(colorSpan(C_PUNCT, line, false));
                continue;
            }
            // Task checkbox
            const tM = /^(\s*[-*+]\s+)(\[[ xX]\])(\s+)(.*)$/.exec(line);
            if (tM) {
                const checked = tM[2].toLowerCase() === "[x]";
                out.push(colorSpan(C_LIST, tM[1], false)
                    + colorSpan(checked ? C_DONE : C_TODO, tM[2], false)
                    + preserveSpaces(escapeHtml(tM[3]))
                    + highlightInlineMd(tM[4], checked ? "#7f8a9e" : ""));
                continue;
            }
            // Bullet list item
            const bM = /^(\s*[-*+]\s+)(.*)$/.exec(line);
            if (bM) {
                out.push(colorSpan(C_LIST, bM[1], false) + highlightInlineMd(bM[2]));
                continue;
            }
            // Ordered list item
            const oM = /^(\s*\d+\.\s+)(.*)$/.exec(line);
            if (oM) {
                out.push(colorSpan(C_LIST, oM[1], false) + highlightInlineMd(oM[2]));
                continue;
            }
            // Blockquote / GFM Alert
            const qM = /^(\s*>\s?)(.*)$/.exec(line);
            if (qM) {
                const alertM = /^\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\]/.exec(qM[2].trim());
                if (alertM) {
                    const st = calloutStyle(alertM[1]);
                    out.push(colorSpan(st.color, qM[1] + qM[2], false));
                } else {
                    out.push(colorSpan(C_QUOTE_BAR, qM[1], false) + highlightInlineMd(qM[2], C_QUOTE));
                }
                continue;
            }
            // Regular line with inline Markdown highlighting
            out.push(highlightInlineMd(line));
        }
        if (inFence) flushFence();
        return out.join("<br/>");
    }

    function calloutStyle(kind: string): var {
        switch (kind) {
        case "TIP": return { label: "Tip", icon: "lightbulb", color: "#8bd5a3" };
        case "IMPORTANT": return { label: "Important", icon: "priority_high", color: "#cba6f7" };
        case "WARNING": return { label: "Warning", icon: "warning", color: "#f9c97c" };
        case "CAUTION": return { label: "Caution", icon: "report", color: "#f38ba8" };
        default: return { label: "Note", icon: "info", color: "#89b4fa" };
        }
    }

    function parseBlocks(src: string): var {
        const lines = String(src ?? "").replace(/\r\n/g, "\n").split("\n");
        const out = [];
        let i = 0;
        while (i < lines.length) {
            const line = lines[i];
            const trimmed = line.trim();

            if (trimmed === "") {
                i++;
                continue;
            }

            // Collapsible <details><summary>...</summary>...</details>
            if (/^<details\b[^>]*>/i.test(trimmed)) {
                let summary = "Details";
                const inner = [];
                const inlineSum = /<summary>([\s\S]*?)<\/summary>/i.exec(line);
                if (inlineSum) summary = inlineSum[1].trim();
                i++;
                while (i < lines.length && !/^<\/details>/i.test(lines[i].trim())) {
                    const sumLine = /^<summary>([\s\S]*?)<\/summary>\s*$/i.exec(lines[i].trim());
                    if (sumLine) summary = sumLine[1].trim();
                    else inner.push(lines[i]);
                    i++;
                }
                if (i < lines.length) i++;
                out.push({ kind: "details", summary: summary, body: inner.join("\n").trim() });
                continue;
            }

            // Fenced code block
            const fence = /^```([^\s`]*)/.exec(trimmed);
            if (fence) {
                const lang = fence[1] || "";
                const body = [];
                i++;
                while (i < lines.length && !/^```\s*$/.test(lines[i].trim())) {
                    body.push(lines[i]);
                    i++;
                }
                if (i < lines.length) i++;
                out.push({ kind: "code", lang: lang, text: body.join("\n"), lines: body.length });
                continue;
            }

            // Horizontal rule
            if (/^(\*{3,}|-{3,}|_{3,})$/.test(trimmed)) {
                out.push({ kind: "hr", text: "" });
                i++;
                continue;
            }

            // Headings
            const heading = /^(#{1,6})\s+(.*)$/.exec(line);
            if (heading) {
                out.push({ kind: "heading", level: heading[1].length, text: heading[2].trim() });
                i++;
                continue;
            }

            // Standalone image line ![alt](url)
            const img = /^!\[([^\]]*)\]\(([^)]+)\)\s*$/.exec(trimmed);
            if (img) {
                out.push({ kind: "image", alt: img[1].trim(), url: img[2].trim() });
                i++;
                continue;
            }

            // Task list item - [ ] / - [x]
            const task = /^(\s*)[-*+]\s+\[([ xX])\]\s+(.*)$/.exec(line);
            if (task) {
                out.push({
                    kind: "task",
                    done: task[2].toLowerCase() === "x",
                    text: task[3],
                    indent: Math.min(3, Math.floor(task[1].length / 2)),
                    lineIndex: i
                });
                i++;
                continue;
            }

            // Bullet list item
            const bullet = /^(\s*)[-*+]\s+(.*)$/.exec(line);
            if (bullet) {
                out.push({
                    kind: "bullet",
                    text: bullet[2],
                    indent: Math.min(3, Math.floor(bullet[1].length / 2))
                });
                i++;
                continue;
            }

            // Numbered list item
            const ordered = /^(\s*)(\d+)\.\s+(.*)$/.exec(line);
            if (ordered) {
                out.push({
                    kind: "ordered",
                    marker: ordered[2] + ".",
                    text: ordered[3],
                    indent: Math.min(3, Math.floor(ordered[1].length / 2))
                });
                i++;
                continue;
            }

            // Blockquote or GitHub-style callout alert
            if (/^>\s?/.test(line)) {
                const quoteLines = [];
                while (i < lines.length && /^>\s?/.test(lines[i])) {
                    quoteLines.push(lines[i].replace(/^>\s?/, ""));
                    i++;
                }
                const alertMatch = /^\[!(NOTE|TIP|IMPORTANT|WARNING|CAUTION)\]\s*$/i.exec((quoteLines[0] || "").trim());
                if (alertMatch) {
                    out.push({
                        kind: "alert",
                        alertType: alertMatch[1].toUpperCase(),
                        text: quoteLines.slice(1).join("\n").trim()
                    });
                } else {
                    out.push({ kind: "quote", text: quoteLines.join("\n") });
                }
                continue;
            }

            // GFM Table
            if (line.includes("|") && i + 1 < lines.length && /^\s*\|?[\s:|-]+\|[\s:|-]*$/.test(lines[i + 1])) {
                const splitRow = r => r.trim().replace(/^\|/, "").replace(/\|$/, "").split("|").map(c => c.trim());
                const headers = splitRow(line);
                const rows = [];
                i += 2;
                while (i < lines.length && lines[i].trim() !== "" && lines[i].includes("|")) {
                    rows.push(splitRow(lines[i]));
                    i++;
                }
                out.push({ kind: "table", headers: headers, rows: rows });
                continue;
            }

            // Paragraph
            const para = [line];
            i++;
            while (i < lines.length) {
                const nx = lines[i];
                const nt = nx.trim();
                if (nt === "" || /^(#{1,6}\s|```|>\s?|<details\b|[-*+]\s|\d+\.\s|!\[|\*{3,}$|-{3,}$|_{3,}$)/.test(nt)) break;
                para.push(nx);
                i++;
            }
            out.push({ kind: "para", text: para.join(" ") });
        }
        return out;
    }

    ColumnLayout {
        anchors.fill: parent
        spacing: 0

        // Compact interactive status bar inside Preview (task progress + TOC outline jump)
        Rectangle {
            visible: preview.blocks.length > 0 && (preview.headings.length >= 2 || preview.taskStats.total > 0)
            Layout.fillWidth: true
            Layout.preferredHeight: 30
            color: Qt.alpha(Theme.text, 0.025)

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Qt.alpha(Theme.text, 0.06)
            }

            RowLayout {
                anchors.fill: parent
                anchors.leftMargin: 12
                anchors.rightMargin: 10
                spacing: 8

                // Live clickable outline pill
                AbstractButton {
                    visible: preview.headings.length >= 2
                    Layout.preferredHeight: 21
                    padding: 0
                    hoverEnabled: true
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    onClicked: preview.outlineOpen = !preview.outlineOpen
                    background: Rectangle {
                        radius: 6
                        color: preview.outlineOpen
                            ? Qt.alpha(Theme.accent, 0.22)
                            : (parent.hovered ? Qt.alpha(Theme.text, 0.09) : Qt.alpha(Theme.text, 0.05))
                    }
                    contentItem: RowLayout {
                        anchors.centerIn: parent
                        spacing: 4
                        Ui.MaterialSymbol {
                            Layout.leftMargin: 6
                            text: "toc"
                            iconSize: 13
                            color: preview.outlineOpen ? Theme.accent : Theme.subtext
                        }
                        Text {
                            Layout.rightMargin: 6
                            text: preview.headings.length + " sections"
                            font.family: "Google Sans Flex"
                            font.pixelSize: 10
                            font.weight: Font.Normal
                            color: preview.outlineOpen ? Theme.accent : Theme.subtext
                        }
                    }
                }

                Item { Layout.fillWidth: true }

                // Live task completion progress bar
                RowLayout {
                    visible: preview.taskStats.total > 0
                    spacing: 6
                    Text {
                        text: preview.taskStats.done + "/" + preview.taskStats.total
                        font.family: "Google Sans Flex"
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        font.features: ({ "tnum": 1 })
                        color: preview.taskStats.done === preview.taskStats.total ? Theme.accent : Theme.subtext
                    }
                    Rectangle {
                        Layout.preferredWidth: 58
                        Layout.preferredHeight: 4
                        radius: 2
                        color: Qt.alpha(Theme.text, 0.12)
                        Rectangle {
                            height: parent.height
                            radius: 2
                            width: parent.width * (preview.taskStats.done / Math.max(1, preview.taskStats.total))
                            color: Theme.accent
                            Behavior on width { NumberAnimation { duration: 180; easing.type: Easing.OutCubic } }
                        }
                    }
                }
            }
        }

        // Expandable TOC jump drawer
        Rectangle {
            visible: preview.outlineOpen && preview.headings.length >= 2
            Layout.fillWidth: true
            Layout.preferredHeight: Math.min(132, tocCol.implicitHeight + 12)
            color: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, "#000000", 0.25)
            clip: true

            Rectangle {
                anchors.bottom: parent.bottom
                anchors.left: parent.left
                anchors.right: parent.right
                height: 1
                color: Qt.alpha(Theme.text, 0.08)
            }

            Flickable {
                anchors.fill: parent
                anchors.margins: 6
                contentHeight: tocCol.implicitHeight
                clip: true
                boundsBehavior: Flickable.StopAtBounds

                ColumnLayout {
                    id: tocCol
                    width: parent.width
                    spacing: 2
                    Repeater {
                        model: preview.headings
                        delegate: AbstractButton {
                            id: tocItem
                            required property var modelData
                            Layout.fillWidth: true
                            Layout.preferredHeight: 24
                            padding: 0
                            hoverEnabled: true
                            HoverHandler { cursorShape: Qt.PointingHandCursor }
                            onClicked: preview.jumpToBlock(tocItem.modelData.blockIndex)
                            background: Rectangle {
                                radius: 6
                                color: tocItem.hovered ? Qt.alpha(Theme.accent, 0.14) : "transparent"
                            }
                            contentItem: Text {
                                anchors.verticalCenter: parent.verticalCenter
                                leftPadding: 8 + Math.max(0, (tocItem.modelData.level - 1)) * 12
                                rightPadding: 8
                                elide: Text.ElideRight
                                text: tocItem.modelData.text
                                font.family: "Google Sans Flex"
                                font.pixelSize: 11
                                font.weight: Font.Normal
                                color: tocItem.hovered ? Theme.accent : (tocItem.modelData.level === 1 ? Theme.text : Theme.subtext)
                            }
                        }
                    }
                }
            }
        }

        // Main preview area
        Item {
            Layout.fillWidth: true
            Layout.fillHeight: true

            // Empty state
            ColumnLayout {
                anchors.centerIn: parent
                visible: preview.blocks.length === 0
                spacing: 8
                Ui.MaterialSymbol {
                    Layout.alignment: Qt.AlignHCenter
                    text: "article"
                    iconSize: 28
                    color: Qt.alpha(Theme.subtext, 0.55)
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Nothing to preview yet"
                    font.family: "Google Sans Flex"
                    font.pixelSize: 13
                    color: Theme.subtext
                }
                Text {
                    Layout.alignment: Qt.AlignHCenter
                    text: "Write Markdown, paste images (Ctrl+V), or open a README.md"
                    font.family: "Google Sans Flex"
                    font.pixelSize: 11
                    color: Qt.alpha(Theme.subtext, 0.72)
                }
            }

            ScrollView {
                id: scroller
                anchors.fill: parent
                clip: true
                visible: preview.blocks.length > 0
                contentWidth: availableWidth
                ScrollBar.vertical: ScrollBar {
                    policy: ScrollBar.AsNeeded
                    width: 5
                    contentItem: Rectangle {
                        radius: 2.5
                        color: Qt.alpha(Theme.text, 0.24)
                    }
                }

                ColumnLayout {
                    width: Math.max(40, scroller.availableWidth - 28)
                    x: 14
                    y: 12
                    spacing: 9

                    Repeater {
                        model: preview.blocks
                        delegate: Loader {
                            id: blockLoader
                            required property var modelData
                            required property int index
                            Layout.fillWidth: true
                            sourceComponent: {
                                switch (modelData.kind) {
                                case "heading": return headingComp;
                                case "hr": return hrComp;
                                case "image": return imageComp;
                                case "code": return codeComp;
                                case "task": return taskComp;
                                case "bullet": return bulletComp;
                                case "ordered": return orderedComp;
                                case "alert": return alertComp;
                                case "details": return detailsComp;
                                case "quote": return quoteComp;
                                case "table": return tableComp;
                                default: return paraComp;
                                }
                            }
                            onYChanged: {
                                if (blockLoader.modelData.kind === "heading") {
                                    preview.headingPositions[String(blockLoader.index)] = blockLoader.y;
                                }
                            }
                            onLoaded: {
                                if (item && "block" in item) item.block = blockLoader.modelData;
                                if (blockLoader.modelData.kind === "heading") {
                                    preview.headingPositions[String(blockLoader.index)] = blockLoader.y;
                                }
                            }
                        }
                    }

                    Item { Layout.preferredHeight: 16 }
                }
            }
        }
    }

    // Inline interactive image lightbox overlay
    Rectangle {
        anchors.fill: parent
        visible: preview.lightboxOpen
        color: Qt.rgba(0.06, 0.07, 0.09, 0.90)
        z: 30

        MouseArea {
            anchors.fill: parent
            onClicked: preview.closeLightbox()
        }

        ColumnLayout {
            anchors.fill: parent
            anchors.margins: 14
            spacing: 10

            RowLayout {
                Layout.fillWidth: true
                spacing: 6
                Text {
                    Layout.fillWidth: true
                    text: preview.lightboxAlt || preview.lightboxRawUrl || "Image preview"
                    elide: Text.ElideMiddle
                    font.family: "Google Sans Flex"
                    font.pixelSize: 12
                    font.weight: Font.Normal
                    color: Theme.text
                }
                AbstractButton {
                    Layout.preferredHeight: 26
                    padding: 0
                    hoverEnabled: true
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    onClicked: preview.copyRequested(preview.lightboxRawUrl)
                    background: Rectangle {
                        radius: 8
                        color: parent.hovered ? Qt.alpha(Theme.text, 0.14) : Qt.alpha(Theme.text, 0.08)
                    }
                    contentItem: RowLayout {
                        anchors.centerIn: parent
                        spacing: 4
                        Ui.MaterialSymbol { Layout.leftMargin: 8; text: "content_copy"; iconSize: 13; color: Theme.text }
                        Text { Layout.rightMargin: 8; text: "Path"; font.family: "Google Sans Flex"; font.pixelSize: 11; color: Theme.text }
                    }
                }
                AbstractButton {
                    Layout.preferredHeight: 26
                    padding: 0
                    hoverEnabled: true
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    onClicked: Qt.openUrlExternally(preview.lightboxUrl)
                    background: Rectangle {
                        radius: 8
                        color: parent.hovered ? Qt.alpha(Theme.accent, 0.28) : Qt.alpha(Theme.accent, 0.18)
                    }
                    contentItem: RowLayout {
                        anchors.centerIn: parent
                        spacing: 4
                        Ui.MaterialSymbol { Layout.leftMargin: 8; text: "open_in_new"; iconSize: 13; color: Theme.accent }
                        Text { Layout.rightMargin: 8; text: "Open"; font.family: "Google Sans Flex"; font.pixelSize: 11; color: Theme.accent }
                    }
                }
                AbstractButton {
                    Layout.preferredWidth: 26
                    Layout.preferredHeight: 26
                    padding: 0
                    hoverEnabled: true
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    onClicked: preview.closeLightbox()
                    background: Rectangle {
                        radius: 13
                        color: parent.hovered ? Qt.alpha(Theme.text, 0.16) : Qt.alpha(Theme.text, 0.08)
                    }
                    contentItem: Ui.MaterialSymbol { anchors.centerIn: parent; text: "close"; iconSize: 14; color: Theme.text }
                }
            }

            Item {
                Layout.fillWidth: true
                Layout.fillHeight: true
                Image {
                    anchors.fill: parent
                    source: preview.lightboxOpen ? preview.lightboxUrl : ""
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    mipmap: true
                    asynchronous: true
                }
            }
        }
    }

    Component {
        id: headingComp
        ColumnLayout {
            id: hRoot
            property var block: ({})
            spacing: 4
            Layout.topMargin: (hRoot.block.level ?? 1) === 1 ? 2 : 6
            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                textFormat: Text.StyledText
                text: preview.inlineHtml(hRoot.block.text ?? "")
                color: (hRoot.block.level ?? 1) <= 2 ? Theme.text : Theme.accent
                linkColor: Theme.accent
                font.family: "Google Sans Flex"
                font.pixelSize: {
                    const lv = hRoot.block.level ?? 1;
                    return lv === 1 ? 21 : lv === 2 ? 17 : lv === 3 ? 15 : 13;
                }
                font.weight: Font.Normal
                onLinkActivated: url => Qt.openUrlExternally(url)
            }
            Rectangle {
                visible: (hRoot.block.level ?? 1) <= 2
                Layout.fillWidth: true
                Layout.preferredHeight: 1
                color: Qt.alpha(Theme.text, (hRoot.block.level ?? 1) === 1 ? 0.14 : 0.08)
            }
        }
    }

    Component {
        id: paraComp
        Text {
            property var block: ({})
            wrapMode: Text.Wrap
            textFormat: Text.StyledText
            text: preview.inlineHtml(block.text ?? "")
            color: Theme.text
            linkColor: Theme.accent
            font.family: "Google Sans Flex"
            font.pixelSize: 13
            lineHeight: 1.42
            onLinkActivated: url => Qt.openUrlExternally(url)
        }
    }

    Component {
        id: hrComp
        Rectangle {
            implicitHeight: 1
            Layout.topMargin: 4
            Layout.bottomMargin: 4
            color: Qt.alpha(Theme.text, 0.14)
        }
    }

    Component {
        id: imageComp
        ColumnLayout {
            id: imgRoot
            property var block: ({})
            readonly property string imgUrl: preview.resolveImageSource(block.url ?? "")
            spacing: 4

            Rectangle {
                id: imgFrame
                Layout.fillWidth: true
                Layout.preferredHeight: {
                    if (img.status !== Image.Ready || img.sourceSize.width <= 0) return 48;
                    const innerW = Math.max(1, width - 12);
                    const scaledH = Math.round(img.sourceSize.height * (innerW / img.sourceSize.width));
                    const maxNatural = Math.max(48, img.sourceSize.height);
                    return Math.min(282, maxNatural, Math.max(48, scaledH)) + 12;
                }
                radius: 12
                color: Qt.alpha(Theme.text, 0.05)
                border.width: 1
                border.color: imgHover.hovered && img.status === Image.Ready
                    ? Qt.alpha(Theme.accent, 0.55) : Qt.alpha(Theme.text, 0.08)
                Behavior on border.color { ColorAnimation { duration: 140 } }

                HoverHandler { id: imgHover }

                Image {
                    id: img
                    anchors.fill: parent
                    anchors.margins: 6
                    source: imgRoot.imgUrl
                    fillMode: Image.PreserveAspectFit
                    smooth: true
                    mipmap: true
                    asynchronous: true
                    cache: true
                }

                // Hover expand badge
                Rectangle {
                    anchors.top: parent.top
                    anchors.right: parent.right
                    anchors.margins: 10
                    width: 24
                    height: 24
                    radius: 7
                    visible: img.status === Image.Ready
                    opacity: imgHover.hovered ? 0.94 : 0
                    color: Qt.rgba(0.08, 0.09, 0.12, 0.78)
                    Behavior on opacity { NumberAnimation { duration: 140 } }
                    Ui.MaterialSymbol {
                        anchors.centerIn: parent
                        text: "zoom_in"
                        iconSize: 14
                        color: Theme.text
                    }
                }

                RowLayout {
                    anchors.centerIn: parent
                    visible: img.status === Image.Error || img.status === Image.Null
                    spacing: 6
                    Ui.MaterialSymbol {
                        text: "broken_image"
                        iconSize: 16
                        color: Theme.subtext
                    }
                    Text {
                        text: imgRoot.block.alt || imgRoot.block.url || "Image unavailable"
                        font.family: "Google Sans Flex"
                        font.pixelSize: 11
                        color: Theme.subtext
                    }
                }

                MouseArea {
                    anchors.fill: parent
                    enabled: img.status === Image.Ready
                    cursorShape: Qt.PointingHandCursor
                    onClicked: preview.openLightbox(imgRoot.imgUrl, imgRoot.block.alt ?? "", imgRoot.block.url ?? "")
                }
            }

            Text {
                visible: (imgRoot.block.alt ?? "") !== "" && img.status === Image.Ready
                Layout.fillWidth: true
                horizontalAlignment: Text.AlignHCenter
                text: imgRoot.block.alt ?? ""
                font.family: "Google Sans Flex"
                font.pixelSize: 11
                color: Theme.subtext
                elide: Text.ElideRight
            }
        }
    }

    Component {
        id: codeComp
        Rectangle {
            id: codeCard
            property var block: ({})
            property bool copied: false
            property bool showLines: true
            property bool wrapLines: false
            property bool collapsed: false
            readonly property string normLang: preview.normalizeLang(block.lang ?? "")
            readonly property var rawLines: String(block.text ?? "").split("\n")
            readonly property bool isLong: rawLines.length > 14
            readonly property string gutterText: {
                const nums = [];
                for (let i = 1; i <= rawLines.length; i++) nums.push(String(i));
                return nums.join("\n");
            }
            readonly property string highlightedHtml: preview.highlightCode(block.text ?? "", block.lang ?? "")

            radius: 12
            color: Matus.Theming.mix(Matus.Theming.surfaceContainerHighest, "#000000", 0.38)
            border.width: 1
            border.color: codeHover.hovered ? Qt.alpha(Theme.text, 0.14) : Qt.alpha(Theme.text, 0.08)
            Behavior on border.color { ColorAnimation { duration: 130 } }
            implicitHeight: codeCol.implicitHeight + 16

            HoverHandler { id: codeHover }

            Timer {
                id: copyReset
                interval: 1500
                onTriggered: codeCard.copied = false
            }

            ColumnLayout {
                id: codeCol
                anchors.fill: parent
                anchors.leftMargin: 10
                anchors.rightMargin: 8
                anchors.topMargin: 7
                anchors.bottomMargin: 9
                spacing: 6

                // Code block header bar
                RowLayout {
                    Layout.fillWidth: true
                    spacing: 5

                    Rectangle {
                        Layout.preferredWidth: 7
                        Layout.preferredHeight: 7
                        radius: 3.5
                        color: preview.langDotColor(codeCard.block.lang ?? "")
                    }
                    Text {
                        text: (codeCard.block.lang ?? "") !== "" ? codeCard.block.lang : "text"
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 10
                        font.weight: Font.Normal
                        color: Theme.text
                        opacity: 0.9
                    }
                    Text {
                        text: "· " + codeCard.rawLines.length + (codeCard.rawLines.length === 1 ? " line" : " lines")
                        font.family: "Google Sans Flex"
                        font.pixelSize: 10
                        color: Qt.alpha(Theme.subtext, 0.72)
                    }

                    Item { Layout.fillWidth: true }

                    // Line numbers toggle
                    AbstractButton {
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 20
                        padding: 0
                        hoverEnabled: true
                        ToolTip.visible: hovered && !down
                        ToolTip.delay: 450
                        ToolTip.text: codeCard.showLines ? "Hide line numbers" : "Show line numbers"
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        onClicked: codeCard.showLines = !codeCard.showLines
                        background: Rectangle {
                            radius: 5
                            color: codeCard.showLines ? Qt.alpha(Theme.text, 0.10) : (parent.hovered ? Qt.alpha(Theme.text, 0.08) : "transparent")
                        }
                        contentItem: Text {
                            horizontalAlignment: Text.AlignHCenter
                            verticalAlignment: Text.AlignVCenter
                            text: "#"
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 10
                            color: codeCard.showLines ? Theme.accent : Theme.subtext
                        }
                    }

                    // Wrap toggle
                    AbstractButton {
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 20
                        padding: 0
                        hoverEnabled: true
                        ToolTip.visible: hovered && !down
                        ToolTip.delay: 450
                        ToolTip.text: codeCard.wrapLines ? "Disable line wrap" : "Wrap long lines"
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        onClicked: codeCard.wrapLines = !codeCard.wrapLines
                        background: Rectangle {
                            radius: 5
                            color: codeCard.wrapLines ? Qt.alpha(Theme.text, 0.10) : (parent.hovered ? Qt.alpha(Theme.text, 0.08) : "transparent")
                        }
                        contentItem: Item {
                            Ui.MaterialSymbol {
                                anchors.centerIn: parent
                                text: "wrap_text"
                                iconSize: 13
                                color: codeCard.wrapLines ? Theme.accent : Theme.subtext
                            }
                        }
                    }

                    // Collapse button for long blocks
                    AbstractButton {
                        visible: codeCard.isLong
                        Layout.preferredWidth: 22
                        Layout.preferredHeight: 20
                        padding: 0
                        hoverEnabled: true
                        ToolTip.visible: hovered && !down
                        ToolTip.delay: 450
                        ToolTip.text: codeCard.collapsed ? "Expand code" : "Collapse code"
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        onClicked: codeCard.collapsed = !codeCard.collapsed
                        background: Rectangle {
                            radius: 5
                            color: parent.hovered ? Qt.alpha(Theme.text, 0.09) : "transparent"
                        }
                        contentItem: Item {
                            Ui.MaterialSymbol {
                                anchors.centerIn: parent
                                text: codeCard.collapsed ? "unfold_more" : "unfold_less"
                                iconSize: 13
                                color: Theme.subtext
                            }
                        }
                    }

                    // Copy button
                    AbstractButton {
                        Layout.preferredHeight: 20
                        padding: 0
                        hoverEnabled: true
                        HoverHandler { cursorShape: Qt.PointingHandCursor }
                        onClicked: {
                            preview.copyRequested(codeCard.block.text ?? "");
                            codeCard.copied = true;
                            copyReset.restart();
                        }
                        background: Rectangle {
                            radius: 5
                            color: codeCard.copied
                                ? Qt.alpha(Theme.accent, 0.20)
                                : (parent.hovered ? Qt.alpha(Theme.text, 0.09) : "transparent")
                        }
                        contentItem: RowLayout {
                            anchors.centerIn: parent
                            spacing: 3
                            Ui.MaterialSymbol {
                                Layout.leftMargin: 5
                                text: codeCard.copied ? "check" : "content_copy"
                                iconSize: 12
                                color: codeCard.copied ? Theme.accent : Theme.subtext
                            }
                            Text {
                                Layout.rightMargin: 5
                                text: codeCard.copied ? "Copied" : "Copy"
                                font.family: "Google Sans Flex"
                                font.pixelSize: 10
                                color: codeCard.copied ? Theme.accent : Theme.subtext
                            }
                        }
                    }
                }

                Rectangle {
                    visible: !codeCard.collapsed
                    Layout.fillWidth: true
                    implicitHeight: 1
                    color: Qt.alpha(Theme.text, 0.06)
                }

                // Highlighted code body with optional line gutter
                RowLayout {
                    visible: !codeCard.collapsed
                    Layout.fillWidth: true
                    spacing: 8
                    Layout.topMargin: 1

                    Text {
                        visible: codeCard.showLines
                        Layout.alignment: Qt.AlignTop
                        text: codeCard.gutterText
                        horizontalAlignment: Text.AlignRight
                        font.family: "JetBrainsMono Nerd Font"
                        font.pixelSize: 11
                        lineHeight: 1.44
                        color: Qt.alpha(Theme.subtext, 0.42)
                        renderType: Text.NativeRendering
                    }

                    Rectangle {
                        visible: codeCard.showLines
                        Layout.fillHeight: true
                        Layout.preferredWidth: 1
                        color: Qt.alpha(Theme.text, 0.07)
                    }

                    Flickable {
                        Layout.fillWidth: true
                        implicitHeight: codeText.implicitHeight
                        contentWidth: codeCard.wrapLines ? width : codeText.implicitWidth
                        clip: true
                        boundsBehavior: Flickable.StopAtBounds
                        flickableDirection: Flickable.HorizontalFlick

                        Text {
                            id: codeText
                            width: codeCard.wrapLines ? parent.width : undefined
                            wrapMode: codeCard.wrapLines ? Text.WrapAnywhere : Text.NoWrap
                            textFormat: Text.StyledText
                            text: codeCard.highlightedHtml.replace(/\n/g, "<br/>")
                            font.family: "JetBrainsMono Nerd Font"
                            font.pixelSize: 11
                            font.features: ({ "liga": 0, "calt": 0 })
                            color: "#d8dde8"
                            lineHeight: 1.44
                            renderType: Text.NativeRendering
                        }
                    }
                }
            }
        }
    }

    Component {
        id: alertComp
        Rectangle {
            id: alertBox
            property var block: ({})
            readonly property var st: preview.calloutStyle(block.alertType ?? "NOTE")
            radius: 10
            color: Qt.alpha(st.color, 0.10)
            border.width: 1
            border.color: Qt.alpha(st.color, 0.24)
            implicitHeight: alertCol.implicitHeight + 16

            Rectangle {
                width: 3
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.margins: 6
                radius: 1.5
                color: alertBox.st.color
            }

            ColumnLayout {
                id: alertCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 18
                anchors.rightMargin: 12
                spacing: 4

                RowLayout {
                    spacing: 5
                    Ui.MaterialSymbol {
                        text: alertBox.st.icon
                        iconSize: 14
                        color: alertBox.st.color
                    }
                    Text {
                        text: alertBox.st.label
                        font.family: "Google Sans Flex"
                        font.pixelSize: 12
                        font.weight: Font.Normal
                        color: alertBox.st.color
                    }
                }
                Text {
                    visible: (alertBox.block.text ?? "") !== ""
                    Layout.fillWidth: true
                    wrapMode: Text.Wrap
                    textFormat: Text.StyledText
                    text: preview.inlineHtml(alertBox.block.text ?? "")
                    font.family: "Google Sans Flex"
                    font.pixelSize: 12
                    color: Qt.alpha(Theme.text, 0.90)
                    linkColor: alertBox.st.color
                    lineHeight: 1.38
                    onLinkActivated: url => Qt.openUrlExternally(url)
                }
            }
        }
    }

    Component {
        id: detailsComp
        Rectangle {
            id: detBox
            property var block: ({})
            property bool open: false
            radius: 10
            color: Qt.alpha(Theme.text, 0.045)
            border.width: 1
            border.color: detBox.open ? Qt.alpha(Theme.accent, 0.25) : Qt.alpha(Theme.text, 0.08)
            implicitHeight: detCol.implicitHeight + 12

            ColumnLayout {
                id: detCol
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.top: parent.top
                anchors.margins: 6
                spacing: 6

                AbstractButton {
                    Layout.fillWidth: true
                    Layout.preferredHeight: 26
                    padding: 0
                    hoverEnabled: true
                    HoverHandler { cursorShape: Qt.PointingHandCursor }
                    onClicked: detBox.open = !detBox.open
                    background: Rectangle {
                        radius: 7
                        color: parent.hovered ? Qt.alpha(Theme.text, 0.07) : "transparent"
                    }
                    contentItem: RowLayout {
                        anchors.fill: parent
                        anchors.leftMargin: 6
                        anchors.rightMargin: 6
                        spacing: 6
                        Ui.MaterialSymbol {
                            text: "chevron_right"
                            iconSize: 15
                            color: detBox.open ? Theme.accent : Theme.subtext
                            rotation: detBox.open ? 90 : 0
                            Behavior on rotation { NumberAnimation { duration: 150; easing.type: Easing.OutCubic } }
                        }
                        Text {
                            Layout.fillWidth: true
                            text: detBox.block.summary ?? "Details"
                            font.family: "Google Sans Flex"
                            font.pixelSize: 12
                            font.weight: Font.Normal
                            color: Theme.text
                            elide: Text.ElideRight
                        }
                    }
                }

                Text {
                    visible: detBox.open && (detBox.block.body ?? "") !== ""
                    Layout.fillWidth: true
                    Layout.leftMargin: 24
                    Layout.rightMargin: 8
                    Layout.bottomMargin: 4
                    wrapMode: Text.Wrap
                    textFormat: Text.StyledText
                    text: preview.inlineHtml(detBox.block.body ?? "").replace(/\n/g, "<br/>")
                    font.family: "Google Sans Flex"
                    font.pixelSize: 12
                    color: Qt.alpha(Theme.text, 0.86)
                    linkColor: Theme.accent
                    lineHeight: 1.4
                    onLinkActivated: url => Qt.openUrlExternally(url)
                }
            }
        }
    }

    Component {
        id: taskComp
        RowLayout {
            id: taskItem
            property var block: ({})
            spacing: 8
            Layout.leftMargin: (block.indent ?? 0) * 14

            Rectangle {
                Layout.preferredWidth: 16
                Layout.preferredHeight: 16
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: 2
                radius: 5
                scale: taskMouse.pressed ? 0.86 : (taskMouse.containsMouse ? 1.08 : 1.0)
                color: taskItem.block.done ? Theme.accent : (taskMouse.containsMouse ? Qt.alpha(Theme.accent, 0.14) : "transparent")
                border.width: taskItem.block.done ? 0 : 1.5
                border.color: taskMouse.containsMouse ? Theme.accent : Qt.alpha(Theme.text, 0.42)
                Behavior on color { ColorAnimation { duration: 120 } }
                Behavior on scale { Matus.MatusAnim { type: Matus.MatusAnim.FastSpatial } }
                Ui.MaterialSymbol {
                    anchors.centerIn: parent
                    visible: !!taskItem.block.done
                    text: "check"
                    iconSize: 12
                    color: Theme.onAccent
                }
                MouseArea {
                    id: taskMouse
                    anchors.fill: parent
                    hoverEnabled: true
                    cursorShape: Qt.PointingHandCursor
                    onClicked: preview.toggleTaskLine(taskItem.block.lineIndex)
                }
            }

            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                textFormat: Text.StyledText
                text: preview.inlineHtml(taskItem.block.text ?? "")
                font.family: "Google Sans Flex"
                font.pixelSize: 13
                font.strikeout: !!taskItem.block.done
                color: taskItem.block.done ? Qt.alpha(Theme.text, 0.48) : Theme.text
                linkColor: Theme.accent
                lineHeight: 1.38
                onLinkActivated: url => Qt.openUrlExternally(url)
            }
        }
    }

    Component {
        id: bulletComp
        RowLayout {
            id: bRoot
            property var block: ({})
            spacing: 8
            Layout.leftMargin: (bRoot.block.indent ?? 0) * 14 + 4
            Rectangle {
                Layout.preferredWidth: 5
                Layout.preferredHeight: 5
                Layout.alignment: Qt.AlignTop
                Layout.topMargin: 7
                radius: 2.5
                color: Theme.accent
            }
            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                textFormat: Text.StyledText
                text: preview.inlineHtml(bRoot.block.text ?? "")
                font.family: "Google Sans Flex"
                font.pixelSize: 13
                color: Theme.text
                linkColor: Theme.accent
                lineHeight: 1.38
                onLinkActivated: url => Qt.openUrlExternally(url)
            }
        }
    }

    Component {
        id: orderedComp
        RowLayout {
            id: oRoot
            property var block: ({})
            spacing: 6
            Layout.leftMargin: (oRoot.block.indent ?? 0) * 14 + 2
            Text {
                Layout.alignment: Qt.AlignTop
                text: oRoot.block.marker ?? "1."
                font.family: "Google Sans Flex"
                font.pixelSize: 13
                font.weight: Font.Normal
                font.features: ({ "tnum": 1 })
                color: Theme.accent
            }
            Text {
                Layout.fillWidth: true
                wrapMode: Text.Wrap
                textFormat: Text.StyledText
                text: preview.inlineHtml(oRoot.block.text ?? "")
                font.family: "Google Sans Flex"
                font.pixelSize: 13
                color: Theme.text
                linkColor: Theme.accent
                lineHeight: 1.38
                onLinkActivated: url => Qt.openUrlExternally(url)
            }
        }
    }

    Component {
        id: quoteComp
        Rectangle {
            id: qbox
            property var block: ({})
            radius: 8
            color: Qt.alpha(Theme.accent, 0.08)
            implicitHeight: qtext.implicitHeight + 14
            Rectangle {
                width: 3
                anchors.left: parent.left
                anchors.top: parent.top
                anchors.bottom: parent.bottom
                anchors.topMargin: 6
                anchors.bottomMargin: 6
                anchors.leftMargin: 6
                radius: 1.5
                color: Theme.accent
            }
            Text {
                id: qtext
                anchors.left: parent.left
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
                anchors.leftMargin: 18
                anchors.rightMargin: 12
                wrapMode: Text.Wrap
                textFormat: Text.StyledText
                text: preview.inlineHtml(qbox.block.text ?? "")
                font.family: "Google Sans Flex"
                font.pixelSize: 13
                font.italic: true
                color: Qt.alpha(Theme.text, 0.82)
                linkColor: Theme.accent
                lineHeight: 1.38
                onLinkActivated: url => Qt.openUrlExternally(url)
            }
        }
    }

    Component {
        id: tableComp
        ColumnLayout {
            id: tbl
            property var block: ({})
            spacing: 0

            Rectangle {
                Layout.fillWidth: true
                implicitHeight: hRow.implicitHeight + 10
                radius: 6
                color: Qt.alpha(Theme.text, 0.08)
                RowLayout {
                    id: hRow
                    anchors.fill: parent
                    anchors.leftMargin: 8
                    anchors.rightMargin: 8
                    spacing: 8
                    Repeater {
                        model: tbl.block.headers ?? []
                        delegate: Text {
                            required property string modelData
                            Layout.fillWidth: true
                            Layout.preferredWidth: 1
                            wrapMode: Text.Wrap
                            textFormat: Text.StyledText
                            text: preview.inlineHtml(modelData)
                            font.family: "Google Sans Flex"
                            font.pixelSize: 12
                            font.weight: Font.Normal
                            color: Theme.text
                            linkColor: Theme.accent
                        }
                    }
                }
            }
            Repeater {
                model: tbl.block.rows ?? []
                delegate: Rectangle {
                    id: tRow
                    required property var modelData
                    required property int index
                    Layout.fillWidth: true
                    implicitHeight: rLayout.implicitHeight + 8
                    color: tRow.index % 2 === 1 ? Qt.alpha(Theme.text, 0.03) : "transparent"
                    Rectangle {
                        anchors.bottom: parent.bottom
                        anchors.left: parent.left
                        anchors.right: parent.right
                        height: 1
                        color: Qt.alpha(Theme.text, 0.06)
                    }
                    RowLayout {
                        id: rLayout
                        anchors.fill: parent
                        anchors.leftMargin: 8
                        anchors.rightMargin: 8
                        spacing: 8
                        Repeater {
                            model: tRow.modelData ?? []
                            delegate: Text {
                                required property string modelData
                                Layout.fillWidth: true
                                Layout.preferredWidth: 1
                                wrapMode: Text.Wrap
                                textFormat: Text.StyledText
                                text: preview.inlineHtml(modelData)
                                font.family: "Google Sans Flex"
                                font.pixelSize: 12
                                color: Qt.alpha(Theme.text, 0.88)
                                linkColor: Theme.accent
                            }
                        }
                    }
                }
            }
        }
    }
}
