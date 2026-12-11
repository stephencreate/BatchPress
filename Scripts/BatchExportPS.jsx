// BatchExportPS - Headless Photoshop exporter for Batchpress
// Variables injected: BATCHPRESS_FILES, BATCHPRESS_OUTPUT, BATCHPRESS_PREVIEW, BATCHPRESS_SETTINGS

(function () {

    if (typeof BATCHPRESS_FILES === "undefined" || !BATCHPRESS_FILES.length) {
        alert("Batchpress: No files supplied."); return;
    }

    var outPath  = decodeURI(BATCHPRESS_OUTPUT || "");
    var resultName = (typeof BATCHPRESS_RESULT_FILE !== "undefined" && BATCHPRESS_RESULT_FILE)
        ? String(BATCHPRESS_RESULT_FILE) : "batchpress_result.txt";
    var s        = BATCHPRESS_SETTINGS || {};
    var suffix   = String(s.suffix || "");
    var isPreview = (BATCHPRESS_PREVIEW === true || BATCHPRESS_PREVIEW === "true");
    var fmt      = s.format    || "JPEG";
    var quality  = parseInt(s.quality  || "10", 10);
    var dpi      = parseInt(s.dpi      || "300", 10);
    var resample = (s.resample !== "false");
    var sharpen  = (s.sharpen  === "true");
    var keepMeta = (s.metadata !== "false");
    var doResize = (s.resize   === "true");
    var resizePx = parseInt(s.resizePx || "2000", 10);
    var colorMode= s.colorMode || "RGB";

    var outFolder = new Folder(outPath);
    if (!outFolder.exists) { alert("Batchpress: Output folder not found:\n" + outPath); return; }

    var files = isPreview ? [BATCHPRESS_FILES[0]] : BATCHPRESS_FILES;
    var ok = 0, fail = 0, log = [];
    var prevDialogs = app.displayDialogs;
    app.displayDialogs = DialogModes.NO;

    for (var i = 0; i < files.length; i++) {
        var doc = null;
        var rawPath = String(files[i]);
        var filePath;
        try { filePath = decodeURI(rawPath); } catch (e0) { filePath = rawPath; }
        try {
            var src = new File(filePath);
            if (!src.exists) { log.push("FAIL: " + filePath + " - not found"); fail++; continue; }

            doc = app.open(src);
            try { doc.flatten(); } catch(e) {}

            // Colour mode
            try {
                if (colorMode === "RGB" && doc.mode !== DocumentMode.RGB) doc.changeMode(ChangeMode.RGB);
                else if (colorMode === "CMYK" && doc.mode !== DocumentMode.CMYK) doc.changeMode(ChangeMode.CMYK);
                else if (colorMode === "Grayscale" && doc.mode !== DocumentMode.GRAYSCALE) doc.changeMode(ChangeMode.GRAYSCALE);
            } catch(e) {}

            // DPI
            try {
                if (Math.abs(doc.resolution - dpi) > 0.5) {
                    if (resample) {
                        var scale = dpi / doc.resolution;
                        doc.resizeImage(UnitValue(doc.width.as("px")*scale,"px"), UnitValue(doc.height.as("px")*scale,"px"), dpi, ResampleMethod.BICUBICSHARPER);
                    } else {
                        doc.resizeImage(undefined, undefined, dpi, ResampleMethod.NONE);
                    }
                }
            } catch(e) {}

            // Resize longest edge
            if (doResize) {
                try {
                    var w = doc.width.as("px"), h = doc.height.as("px");
                    var scale2 = resizePx / Math.max(w,h);
                    if (scale2 < 1) doc.resizeImage(UnitValue(w*scale2,"px"), UnitValue(h*scale2,"px"), doc.resolution, ResampleMethod.BICUBICSHARPER);
                } catch(e) {}
            }

            // Sharpen
            if (sharpen) { try { doc.activeLayer.applyUnSharpMask(50,1.0,0); } catch(e) {} }

            var base = filePath.substring(filePath.lastIndexOf("/") + 1).replace(/\.[^.]+$/, "") + suffix;
            var outFile, opts;

            if (fmt === "JPEG") {
                try { if (doc.mode !== DocumentMode.RGB) doc.changeMode(ChangeMode.RGB); } catch(e) {}
                outFile = new File(outFolder.fsName + "/" + base + ".jpg");
                opts = new JPEGSaveOptions();
                opts.quality = quality;
                opts.embedColorProfile = keepMeta;
                opts.formatOptions = FormatOptions.STANDARDBASELINE;
                doc.saveAs(outFile, opts, true, Extension.LOWERCASE);

            } else if (fmt === "PNG") {
                outFile = new File(outFolder.fsName + "/" + base + ".png");
                opts = new PNGSaveOptions();
                opts.interlaced = false;
                opts.transparency = true;
                doc.saveAs(outFile, opts, true, Extension.LOWERCASE);

            } else if (fmt === "TIFF") {
                outFile = new File(outFolder.fsName + "/" + base + ".tif");
                opts = new TiffSaveOptions();
                opts.embedColorProfile = keepMeta;
                opts.imageCompression = TIFFEncoding.TIFFLZW;
                opts.layers = false;
                doc.saveAs(outFile, opts, true, Extension.LOWERCASE);

            } else if (fmt === "PDF") {
                try { if (doc.mode !== DocumentMode.RGB && doc.mode !== DocumentMode.CMYK) doc.changeMode(ChangeMode.RGB); } catch(e) {}
                outFile = new File(outFolder.fsName + "/" + base + ".pdf");
                opts = new PDFSaveOptions();
                opts.embedColorProfile = keepMeta;
                opts.preserveEditing = false;
                doc.saveAs(outFile, opts, true, Extension.LOWERCASE);
            }

            doc.close(SaveOptions.DONOTSAVECHANGES);
            doc = null;
            log.push("OK: " + base + "." + fmt.toLowerCase());
            ok++;

        } catch(err) {
            try { if (doc) doc.close(SaveOptions.DONOTSAVECHANGES); } catch(e) {}
            doc = null;
            log.push("FAIL: " + (filePath.split("/").pop()) + " - " + String(err));
            fail++;
        }
    }

    app.displayDialogs = prevDialogs;

    // Write result for Batchpress to read
    try {
        var rf = new File("/tmp/" + resultName);
        rf.encoding = "UTF-8";
        rf.lineFeed = "Unix";
        rf.open("w");
        rf.writeln(ok + " of " + files.length + " exported" + (fail > 0 ? ", " + fail + " failed" : " successfully"));
        for (var r = 0; r < log.length; r++) rf.writeln(log[r]);
        rf.close();
    } catch(e) {}

})();
