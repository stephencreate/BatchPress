// BatchExportAI v5 - Headless Illustrator exporter for Batchpress
// BATCHPRESS_FILES / BATCHPRESS_OUTPUT / BATCHPRESS_PREVIEW / BATCHPRESS_SETTINGS
// are defined by Batchpress directly above this script before it runs.

(function () {

    // Walks from the filesystem root down through each folder component by
    // name, matching via directory listing rather than ever constructing a
    // multi-part path string. This can't be fooled by a colon (or any other
    // character) embedded in a folder/file name - macOS silently stores a
    // literal "/" typed into a Finder name as ":" on disk, and ExtendScript's
    // File/Folder treat BOTH "/" and ":" as valid separators, which is what
    // was breaking path resolution. Walking one component at a time avoids
    // that entirely, since only a single name is ever compared per step.
    function charCodes(s) {
        var out = [];
        for (var i = 0; i < s.length; i++) out.push(s.charCodeAt(i));
        return out.join(",");
    }

    function fuzzyEquals(a, b) {
        // Tolerates case differences and colon/slash swaps (macOS silently
        // swaps these for filenames typed in Finder), in case the exact
        // on-disk representation differs subtly from what we're comparing
        // against (e.g. Unicode normalization differences between the API
        // that gave us the path and the one enumerating the folder).
        var norm = function(s) { return String(s).toLowerCase().replace(/[:\/]/g, "\u0001"); };
        return norm(a) === norm(b);
    }

    function resolveByWalking(fullPath) {
        var parts = fullPath.split("/");
        // ExtendScript's Folder("/") on macOS is already equivalent to
        // /Volumes (it lists mounted volumes directly) rather than true
        // POSIX root - so a leading "Volumes" component in the path isn't
        // a real folder to walk into, it needs to be skipped.
        if (parts.length > 2 && parts[1] === "Volumes") {
            parts = parts.slice(0, 1).concat(parts.slice(2));
        }
        var current = new Folder("/");
        for (var idx = 0; idx < parts.length; idx++) {
            var want = parts[idx];
            if (want === "") continue;  // leading "/" produces an empty first part
            if (!current || !current.exists) {
                return { result: null, failedAt: idx, want: want, reason: "parent folder does not exist", available: [] };
            }
            var entries = null;
            var attemptsLeft = 3;
            while (attemptsLeft > 0) {
                try { entries = current.getFiles(); } catch (eWalk) {
                    return { result: null, failedAt: idx, want: want, reason: "getFiles threw: " + String(eWalk), available: [] };
                }
                // Check if what we want is already in this listing - if so,
                // no need to retry.
                var quickHit = false;
                for (var qi = 0; qi < entries.length; qi++) {
                    var qn = entries[qi].name;
                    try { qn = decodeURI(qn); } catch (eq) {}
                    if (qn === want || fuzzyEquals(qn, want)) { quickHit = true; break; }
                }
                attemptsLeft--;
                if (quickHit || attemptsLeft === 0) break;
                // External/USB drives can have real enumeration lag right
                // after being accessed - give it a moment and try again
                // before concluding something genuinely isn't there.
                $.sleep(700);
            }
            var next = null;
            var fuzzyMatch = null;
            var available = [];
            for (var e = 0; e < entries.length; e++) {
                var entryName = entries[e].name;
                try { entryName = decodeURI(entryName); } catch (eName) {}
                available.push(entryName);
                if (entryName === want) { next = entries[e]; break; }
                if (!fuzzyMatch && fuzzyEquals(entryName, want)) { fuzzyMatch = entries[e]; }
            }
            if (!next && fuzzyMatch) { next = fuzzyMatch; }
            if (!next) {
                var codeInfo = "";
                for (var c = 0; c < available.length; c++) {
                    if (fuzzyEquals(available[c], want)) { codeInfo = " CLOSEST[" + available[c] + "]=" + charCodes(available[c]); break; }
                }
                var resolvedSoFar = "";
                try { resolvedSoFar = current.fsName; } catch (eFs) {}
                return { result: null, failedAt: idx, want: want, wantCodes: charCodes(want),
                          reason: "no match in listing" + codeInfo + " ACTUAL_FOLDER=[" + resolvedSoFar + "]",
                          available: available };
            }
            current = next;
        }
        return { result: current, failedAt: -1, want: "", reason: "", available: [] };
    }

    if (typeof BATCHPRESS_FILES === "undefined" || !BATCHPRESS_FILES || !BATCHPRESS_FILES.length) {
        alert("Batchpress: No files found.");
        return;
    }

    // Illustrator shows a "You are about to run the script..." confirmation
    // the first time a script is run from outside Illustrator itself. This
    // permanently disables it going forward (stored in Illustrator's own
    // preferences) so it only ever appears once per install, not per file.
    try { app.preferences.setBooleanPreference("ShowExternalJSXWarning", false); } catch (e) {}

    var outPath     = decodeURI(String(BATCHPRESS_OUTPUT || ""));
    var resultName  = (typeof BATCHPRESS_RESULT_FILE !== "undefined" && BATCHPRESS_RESULT_FILE)
        ? String(BATCHPRESS_RESULT_FILE) : "batchpress_result.txt";
    var isPreview   = (String(BATCHPRESS_PREVIEW) === "true");
    var s           = BATCHPRESS_SETTINGS || {};
    var suffix      = String(s.suffix || "");
    var fmt         = String(s.format    || "PDF").toUpperCase();
    var dpi         = parseInt(s.dpi     || "150", 10);
    var scalePct    = Math.round((dpi / 72) * 100);  // Illustrator scales from a 72dpi baseline
    var transparent = (String(s.transparent) !== "false");
    var qualVal     = parseInt(s.quality || "10", 10);
    var jpegQuality = Math.round((qualVal / 12) * 100);

    var outFolder = new Folder(outPath);
    if (!outFolder.exists) { alert("Batchpress: Output folder not found:\n" + outPath); return; }

    // Suppress alert dialogs (missing color profile, missing fonts, etc.) so
    // a batch run never sits there waiting for someone to click OK. Restored
    // at the end regardless of how the loop finishes.
    var prevUIL = app.userInteractionLevel;
    app.userInteractionLevel = UserInteractionLevel.DONTDISPLAYALERTS;

    var files = isPreview ? [BATCHPRESS_FILES[0]] : BATCHPRESS_FILES;
    var ok = 0, fail = 0, log = [];

    for (var i = 0; i < files.length; i++) {
        var doc = null;
        var rawPath = String(files[i]);
        var filePath;
        try { filePath = decodeURI(rawPath); } catch (e) { filePath = rawPath; }

        try {
            var src = new File(filePath);
            var walkInfo = null;

            if (!src.exists) {
                walkInfo = resolveByWalking(filePath);
                if (walkInfo && walkInfo.result && walkInfo.result.exists) { src = walkInfo.result; }
            }

            if (!src.exists) {
                var diag = "not found";
                if (walkInfo) {
                    var avail = walkInfo.available.length ? walkInfo.available.slice(0,8).join(", ") : "(none)";
                    diag = "not found - walk failed at part " + walkInfo.failedAt + " (\"" + walkInfo.want +
                           "\" codes=" + walkInfo.wantCodes + "), " + walkInfo.reason + ". Available there: " + avail;
                }
                log.push("FAIL: " + filePath + " - " + diag); fail++; continue;
            }

            doc = app.open(src);

            // Convert CMYK to RGB once per document before any raster export.
            // Illustrator's PNG24/JPEG exporters always output RGB, but if the
            // document colour space is CMYK the conversion is done internally
            // with no colour management, producing muddy colours and broken
            // transparency. Doing it explicitly here uses the document's own
            // colour profile for a correct conversion.
            if (fmt === "JPEG" || fmt === "PNG") {
                try {
                    if (doc.documentColorSpace === DocumentColorSpace.CMYK) {
                        doc.changeColorSpace(DocumentColorSpace.RGB);
                    }
                } catch (eCs) {}
            }

            // Derive the base name from our own known-good filePath rather
            // than src.name, which can still carry ExtendScript's internal
            // URI-style encoding.
            var origName = (typeof BATCHPRESS_ORIGINAL_NAMES !== "undefined" && BATCHPRESS_ORIGINAL_NAMES && BATCHPRESS_ORIGINAL_NAMES[i])
                ? String(BATCHPRESS_ORIGINAL_NAMES[i])
                : filePath.substring(filePath.lastIndexOf("/") + 1);
            var base = origName.replace(/\.[^.]+$/, "") + suffix;

            if (fmt === "PDF") {
                var pdfOpts = new PDFSaveOptions();
                pdfOpts.compatibility = PDFCompatibility.ACROBAT5;
                pdfOpts.generateThumbnails = false;
                pdfOpts.preserveEditability = false;
                var pdfOut = new File(outFolder.fsName + "/" + base + ".pdf");
                doc.saveAs(pdfOut, pdfOpts);
                doc.close(SaveOptions.DONOTSAVECHANGES); doc = null;
                log.push(pdfOut.exists ? "OK: " + base + ".pdf" : "FAIL: " + base + " - not created");
                if (pdfOut.exists) ok++; else fail++;

            } else if (fmt === "JPEG" || fmt === "PNG") {
                var abCount = 1;
                try { abCount = doc.artboards.length; } catch (eAb) {}
                var lastErr = null;

                for (var abIdx = 0; abIdx < abCount; abIdx++) {
                    try { doc.artboards.setActiveArtboardIndex(abIdx); } catch (eSet) {}

                    // Only append an artboard number when there's more than
                    // one artboard, so a single-artboard file keeps its plain
                    // name. Named abSuffix (not suffix) deliberately - reusing
                    // "suffix" here would silently overwrite the user's own
                    // suffix variable declared above, since var is function-
                    // scoped in JS, not block-scoped.
                    var abSuffix = abCount > 1 ? ("-" + (abIdx+1 < 10 ? "0" : "") + (abIdx+1)) : "";
                    var ext = (fmt === "JPEG") ? ".jpg" : ".png";
                    var realName = base + abSuffix + ext;
                    // Illustrator has a confirmed bug where exportFile() itself
                    // replaces spaces with hyphens in the filename (affects
                    // JPEG/PNG/GIF specifically, not TIFF/SVG) - export to a
                    // safe temp name with no spaces first. The rename to the
                    // real name happens from Swift's side after this script
                    // has actually finished (not here - Illustrator defers
                    // writing the file to disk until the whole script/
                    // automation call completes, so checking or renaming it
                    // mid-script can't reliably work, same issue as before).
                    var tempName = "bp_tmp_" + Math.floor(Math.random() * 1000000000) + ext;
                    var outFile = new File(outFolder.fsName + "/" + tempName);
                    log.push("RENAME_FROM:" + tempName);
                    log.push("RENAME_TO:" + realName);

                    try {
                        if (fmt === "JPEG") {
                            var jpgOpts = new ExportOptionsJPEG();
                            jpgOpts.qualitySetting = jpegQuality;
                            jpgOpts.horizontalScale = scalePct;
                            jpgOpts.verticalScale = scalePct;
                            jpgOpts.antiAliasing = true;
                            jpgOpts.artBoardClipping = true;
                            doc.exportFile(outFile, ExportType.JPEG, jpgOpts);
                        } else {
                            var pngOpts = new ExportOptionsPNG24();
                            pngOpts.horizontalScale = scalePct;
                            pngOpts.verticalScale = scalePct;
                            pngOpts.transparency = transparent;
                            pngOpts.antiAliasing = true;
                            pngOpts.artBoardClipping = true;

                            // EPS transparency fix: EPS format has no native
                            // alpha channel — when Illustrator opens an EPS it
                            // generates a white background (sometimes as a path
                            // item, sometimes baked into the PostScript itself).
                            // The reliable fix is to temporarily hide any item
                            // (path, group, or compound path) that is:
                            //   • unlocked and not already hidden
                            //   • filled with a white/near-white solid colour
                            //   • covers at least 90% of the artboard area
                            // We hide rather than delete so the original is
                            // fully restored via DONOTSAVECHANGES when closed.
                            var hiddenForExport = []; // items we temporarily hid
                            if (transparent) {
                                try {
                                    var ab2 = doc.artboards[doc.artboards.getActiveArtboardIndex()];
                                    var abR = ab2.artboardRect; // [L, T, R, B] in pts
                                    var abW = Math.abs(abR[2] - abR[0]);
                                    var abH = Math.abs(abR[3] - abR[1]);
                                    var abArea = abW * abH;

                                    // Helper: is a colour white/near-white?
                                    function isWhiteFill(fc) {
                                        if (!fc) return false;
                                        if (fc.typename === "RGBColor")
                                            return fc.red > 230 && fc.green > 230 && fc.blue > 230;
                                        if (fc.typename === "GrayColor")
                                            return fc.gray < 15; // 0=white in Illustrator GrayColor
                                        if (fc.typename === "CMYKColor")
                                            return fc.cyan < 10 && fc.magenta < 10 && fc.yellow < 10 && fc.black < 10;
                                        return false;
                                    }

                                    // Helper: does item's bounds cover >= 90% of artboard?
                                    function coversArtboard(item) {
                                        try {
                                            var gb = item.geometricBounds; // [L,T,R,B]
                                            var iW = Math.abs(gb[2] - gb[0]);
                                            var iH = Math.abs(gb[3] - gb[1]);
                                            return (iW * iH) >= abArea * 0.9;
                                        } catch(e) { return false; }
                                    }

                                    // Helper: hide item if it looks like a white bg
                                    function hideIfWhiteBg(item) {
                                        try {
                                            if (item.hidden || item.locked) return;
                                            var fc2 = null;
                                            try { fc2 = item.fillColor; } catch(e) {}
                                            // For groups/compound paths check first child
                                            if (!fc2 && item.typename === "GroupItem" && item.pageItems.length > 0) {
                                                try { fc2 = item.pageItems[0].fillColor; } catch(e) {}
                                            }
                                            if (isWhiteFill(fc2) && coversArtboard(item)) {
                                                item.hidden = true;
                                                hiddenForExport.push(item);
                                            }
                                        } catch(eH) {}
                                    }

                                    // Check top-level page items (paths, groups,
                                    // compound paths that form the EPS white bg)
                                    for (var pi3 = 0; pi3 < doc.pageItems.length; pi3++) {
                                        hideIfWhiteBg(doc.pageItems[pi3]);
                                    }
                                } catch (eBg) {}
                            }

                            doc.exportFile(outFile, ExportType.PNG24, pngOpts);

                            // Restore any items we temporarily hid
                            for (var ri = 0; ri < hiddenForExport.length; ri++) {
                                try { hiddenForExport[ri].hidden = false; } catch(eR) {}
                            }
                        }
                    } catch (eExport) {
                        lastErr = String(eExport);
                    }
                    // No wait here - Illustrator appears to defer actual disk
                    // writes until the whole script/automation call finishes,
                    // so checking file existence mid-script can never see it
                    // succeed early. Just move straight to the next artboard
                    // as fast as possible; Swift verifies the real result
                    // after this script has fully completed.
                }

                doc.close(SaveOptions.DONOTSAVECHANGES); doc = null;

                if (lastErr) {
                    log.push("FAIL: " + base + " - exportFile threw: " + lastErr);
                    fail++;
                } else {
                    // No placeholder logged here - Swift independently checks
                    // the output folder for the expected files once this
                    // script has actually finished, since it already knows
                    // the input filename, output folder, and suffix.
                    ok++;
                }
            }

        } catch (err) {
            try { if (doc) doc.close(SaveOptions.DONOTSAVECHANGES); } catch (e) {}
            doc = null;
            log.push("FAIL: " + filePath.split("/").pop() + " - " + String(err));
            fail++;
        }
    }

    // Write result to /tmp so BatchPress (sandboxed) can read it
    try {
        var rf = new File("/tmp/" + resultName);
        rf.encoding = "UTF-8";
        rf.lineFeed = "Unix";
        rf.open("w");
        rf.writeln(ok + " of " + files.length + " exported" + (fail > 0 ? ", " + fail + " failed" : " successfully"));
        for (var r = 0; r < log.length; r++) rf.writeln(log[r]);
        rf.close();
    } catch (e) {}

    app.userInteractionLevel = prevUIL;

})();
