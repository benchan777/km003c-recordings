ObjC.import("Foundation");

function quote(value) {
    return "'" + String(value).replace(/'/g, "'\\''") + "'";
}
function slug(name) {
    return String(name).split(".")[0].replace(/[^A-Za-z0-9_-]/g, "").slice(0, 48) || "recording";
}
function run() {
    const ui = Application.currentApplication();
    ui.includeStandardAdditions = true;
    const title = "KM003C Offline Recordings";
    const resources = ObjC.unwrap($.NSBundle.mainBundle.resourcePath);
    const engine = resources + "/meter_core.py";
    const python = [
        "/opt/homebrew/bin/python3", "/usr/local/bin/python3", "/usr/bin/python3"
    ].find(path => $.NSFileManager.defaultManager.isExecutableFileAtPath(path));
    function ask(text, buttons, defaultButton, cancelButton) {
        const options = { withTitle: title, buttons, defaultButton };
        if (cancelButton) options.cancelButton = cancelButton;
        return ui.displayDialog(text, options).buttonReturned;
    }
    function meter(args) {
        if (!python) throw Error("Python 3 is required. See README.md in the setup folder.");
        return ui.doShellScript([python, engine].concat(args).map(quote).join(" "));
    }
    while (true) {
        try {
            const action = ask(
                "Use a USB data cable from this Mac to the meter’s HID port. Close PowerScope and finish any active recording on the meter.",
                ["Quit", "List Recordings"], "List Recordings", "Quit"
            );
            if (action !== "List Recordings") return;
            const entries = JSON.parse(meter(["list"]));
            if (!entries.length) {
                ask("There are no saved recordings. Check Storage > Data on the meter.", ["OK"], "OK");
                continue;
            }
            const items = entries.map((entry, idx) =>
                (idx + 1) + ". " + entry.filename + "  ·  " + entry.sample_count + " samples  ·  " + entry.interval_ms + " ms"
            );
            const selected = ui.chooseFromList(items, {
                withTitle: title, withPrompt: "Select an onboard recording to export.",
                defaultItems: [items[0]], okButtonName: "Continue", cancelButtonName: "Back"
            });
            if (!selected || !selected.length) continue;
            const idx = items.indexOf(selected[0]);
            if (idx < 0) throw Error("Could not identify the selected recording.");
            const entry = entries[idx];
            const choice = ask("Export " + entry.filename + ".", ["Back", "Raw JSON", "Compatible CSV"], "Compatible CSV", "Back");
            if (choice === "Back") continue;
            const format = choice === "Raw JSON" ? "json" : "csv";
            const filename = slug(entry.filename) + (format === "json" ? "-raw.json" : "-converted.csv");
            const destination = ui.chooseFileName({
                withPrompt: "Save the downloaded recording",
                defaultName: filename
            });
            const summary = meter(["export", idx, entry.filename, entry.sample_count,
                                    entry.interval_ms, format, destination.toString()]);
            ask(summary, ["OK"], "OK");
        } catch (error) {
            if (error.errorNumber === -128 || /user canceled/i.test(String(error.message))) return;
            ask(String(error.message || error) + "\n\nIf the meter is not detected, try a known USB data cable and close other meter apps.",
                ["OK"], "OK");
            return;
        }
    }
}
