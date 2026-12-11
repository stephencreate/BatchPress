// BatchPress - BatchPackageINDD.jsx
// Packages each INDD file into its own folder in the output directory

#target indesign

var files   = BATCHPRESS_FILES;
var outRoot = BATCHPRESS_OUTPUT;
var results = [];

for (var i = 0; i < files.length; i++) {
    try {
        var docFile = new File(files[i]);
        if (!docFile.exists) {
            results.push("SKIP: " + docFile.name + " (not found)");
            continue;
        }

        var doc = app.open(docFile, false);

        // Update links before packaging
        try {
            for (var l = 0; l < doc.links.length; l++) {
                try { doc.links[l].update(); } catch(le) {}
            }
        } catch(le) {}

        // Package folder named after document
        var docName = docFile.name.replace(/\.indd$/i, "");
        var pkgFolder = new Folder(outRoot + "/" + docName + "_Package");

        // Use packageForPrint with correct InDesign JS API signature
        // packageForPrint(to, copyingFonts, copyingLinkedGraphics, copyingProfiles, updatingGraphics, includingHiddenLayers, ignorePreflightErrors, creatingReport, includeIdml, includePdf, pdfStyle, useDocumentHyphenationExceptions)
        doc.packageForPrint(
            pkgFolder,   // destination folder
            true,        // copy fonts
            true,        // copy linked graphics
            true,        // copy colour profiles
            true,        // update graphics links in package
            true,        // include hidden layers
            true,        // ignore preflight errors
            true,        // create package report
            true,        // include IDML
            false,       // include PDF (skip - avoids preset issues)
            "",          // PDF style name
            false        // use document hyphenation exceptions
        );

        doc.close(SaveOptions.NO);
        results.push("OK: " + docName + "_Package");

    } catch(e) {
        results.push("ERROR: " + docFile.name + " - " + e.message);
    }
}

// Write results
var rf = new File("/tmp/batchpress_result.txt");
rf.open("w");
rf.write(results.length + " of " + files.length + " packaged successfully\n" + results.join("\n"));
rf.close();
