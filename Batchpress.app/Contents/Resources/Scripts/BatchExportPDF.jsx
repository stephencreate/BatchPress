// BatchExportPDF+JPEG v2 - Headless InDesign exporter for Batchpress
// Supports: INDD -> PDF, JPEG, PNG

(function () {

    if (typeof BATCHPRESS_FILES === "undefined" || !BATCHPRESS_FILES.length) {
        alert("Batchpress: No files supplied."); return;
    }

    var outPath   = decodeURI(String(BATCHPRESS_OUTPUT || ""));
    var resultName = (typeof BATCHPRESS_RESULT_FILE !== "undefined" && BATCHPRESS_RESULT_FILE)
        ? String(BATCHPRESS_RESULT_FILE) : "batchpress_result.txt";
    var isPreview = (String(BATCHPRESS_PREVIEW) === "true");
    var s         = BATCHPRESS_SETTINGS || {};
    var suffix    = String(s.suffix || "");
    var fmt       = String(s.format || "PDF").toUpperCase();

    // PDF settings
    var presetName  = String(s.preset || "");
    // "Update links" checkbox in the app (defaults to on if not supplied)
    var updateLinks = (String(s.updateLinks) !== "false");

    // JPEG/PNG settings
    var jpegQuality = parseInt(s.jpegQuality || "80", 10);
    var resolution  = parseInt(s.resolution  || "150", 10);
    var colorSpace  = String(s.colorSpace    || "RGB");
    var exportPages = String(s.exportPages   || "all"); // "all", "range", "spreads"
    var pageRange   = String(s.pageRange     || "");
    var spreads     = (String(s.spreads)     === "true");
    var antiAlias   = (String(s.antiAlias)   !== "false");

    var outFolder = new Folder(outPath);
    if (!outFolder.exists) {
        alert("Batchpress: Output folder not found:\n" + outPath); return;
    }

    var files = isPreview ? [BATCHPRESS_FILES[0]] : BATCHPRESS_FILES;
    var ok = 0, fail = 0, log = [];
    var prevUIL = app.scriptPreferences.userInteractionLevel;

    for (var i = 0; i < files.length; i++) {
        var doc = null;
        var rawPath = String(files[i]);
        var filePath;
        try { filePath = decodeURI(rawPath); } catch (e0) { filePath = rawPath; }

        try {
            var src = new File(filePath);
            if (!src.exists) {
                log.push("FAIL: " + filePath + " - not found");
                fail++; continue;
            }

            doc = app.open(src, false);

            // Update stale links (only when the "Update links" box is ticked)
            if (updateLinks) {
                try {
                    for (var L = doc.links.length - 1; L >= 0; L--) {
                        try {
                            if (doc.links[L].status === LinkStatus.LINK_OUT_OF_DATE)
                                doc.links[L].update();
                        } catch (le) {}
                    }
                } catch (le2) {}
            }

            var base = filePath.substring(filePath.lastIndexOf("/") + 1).replace(/\.indd$/i, "") + suffix;

            if (fmt === "PDF") {
                // --- PDF Export ---
                var preset = null;
                if (presetName) {
                    for (var p = 0; p < app.pdfExportPresets.length; p++) {
                        if (app.pdfExportPresets[p].name === presetName) {
                            preset = app.pdfExportPresets[p]; break;
                        }
                    }
                }
                if (!preset && app.pdfExportPresets.length > 0)
                    preset = app.pdfExportPresets[0];
                if (!preset) { log.push("FAIL: " + base + " - no PDF preset"); fail++; doc.close(SaveOptions.NO); continue; }

                var pdfOut = new File(outFolder.fsName + "/" + base + (isPreview ? "_PREVIEW" : "") + ".pdf");
                app.scriptPreferences.userInteractionLevel = UserInteractionLevels.INTERACT_WITH_ALERTS;
                doc.exportFile(ExportFormat.PDF_TYPE, pdfOut, false, preset);
                app.scriptPreferences.userInteractionLevel = prevUIL;
                doc.close(SaveOptions.NO); doc = null;
                log.push("OK: " + base + ".pdf"); ok++;

            } else if (fmt === "JPEG" || fmt === "PNG") {
                // --- JPEG/PNG Export via InDesign's export ---
                var imgFmt  = (fmt === "JPEG") ? ExportFormat.JPG : ExportFormat.PNG;
                var imgExt  = (fmt === "JPEG") ? ".jpg" : ".png";

                // Set up JPEG/PNG export preferences
                if (fmt === "JPEG") {
                    app.jpegExportPreferences.exportResolution     = resolution;
                    app.jpegExportPreferences.jpegQuality          = JPEGOptionsQuality.HIGH;
                    app.jpegExportPreferences.jpegColorSpace       =
                        colorSpace === "CMYK" ? JpegColorSpaceEnum.CMYK : JpegColorSpaceEnum.RGB;
                    app.jpegExportPreferences.antiAlias            = antiAlias;
                    app.jpegExportPreferences.simulateOverprint    = false;
                    app.jpegExportPreferences.exportingSpread      = spreads;
                    if (jpegQuality >= 90)      app.jpegExportPreferences.jpegQuality = JPEGOptionsQuality.MAXIMUM;
                    else if (jpegQuality >= 70) app.jpegExportPreferences.jpegQuality = JPEGOptionsQuality.HIGH;
                    else if (jpegQuality >= 50) app.jpegExportPreferences.jpegQuality = JPEGOptionsQuality.MEDIUM;
                    else                        app.jpegExportPreferences.jpegQuality = JPEGOptionsQuality.LOW;
                } else {
                    app.pngExportPreferences.exportResolution  = resolution;
                    app.pngExportPreferences.antiAlias         = antiAlias;
                    app.pngExportPreferences.exportingSpread   = spreads;
                    app.pngExportPreferences.transparentBackground = true;
                    app.pngExportPreferences.pngColorSpace     =
                        colorSpace === "CMYK" ? PNGColorSpaceEnum.CMYK : PNGColorSpaceEnum.RGB;
                }

                // Export pages
                if (exportPages === "range" && pageRange.length > 0) {
                    // Export specific page range
                    app.jpegExportPreferences.pageString = pageRange;
                    app.pngExportPreferences.pageString  = pageRange;
                    var imgOut = new File(outFolder.fsName + "/" + base + imgExt);
                    doc.exportFile(imgFmt, imgOut, false);
                } else {
                    // Export all pages - InDesign creates base_1.jpg, base_2.jpg etc
                    var imgOut = new File(outFolder.fsName + "/" + base + imgExt);
                    doc.exportFile(imgFmt, imgOut, false);
                }

                doc.close(SaveOptions.NO); doc = null;
                log.push("OK: " + base + imgExt + " (all pages)"); ok++;
            }

        } catch (err) {
            app.scriptPreferences.userInteractionLevel = prevUIL;
            try { if (doc) doc.close(SaveOptions.NO); } catch (e) {}
            doc = null;
            log.push("FAIL: " + filePath.split("/").pop() + " - " + String(err));
            fail++;
        }
    }

    // Write result to /tmp so the calling app (BatchPress) can read it across sandbox boundary
    try {
        var rf = new File("/tmp/" + resultName);
        rf.encoding = "UTF-8";
        rf.lineFeed = "Unix";
        rf.open("w");
        rf.writeln(ok + " of " + files.length + " exported" +
                   (fail > 0 ? ", " + fail + " failed" : " successfully"));
        for (var r = 0; r < log.length; r++) rf.writeln(log[r]);
        rf.close();
    } catch (e) {}

})();
