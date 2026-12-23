// wpctl status also lists video sources. Only parse the audio device sections.
function parse(text) {
    const devices = { sinks: [], sources: [] };
    let section = null;
    for (const line of text.split("\n")) {
        if (line.trim() === "Video") break;
        if (line.includes("Sinks:")) section = devices.sinks;
        else if (line.includes("Sources:")) section = devices.sources;
        else if (/Filters:|Streams:|Devices:|Settings/.test(line)) section = null;
        else if (section) {
            const match = /^(\*?)\s*(\d+)\.\s+(.*?)(?:\s+\[vol:.*\])?$/.exec(line.replace(/│/g, "").trim());
            if (match) section.push({ id: match[2], name: match[2], desc: match[3].trim(), isDefault: match[1] === "*" });
        }
    }
    return devices;
}

function equal(a, b) {
    return a.length === b.length && a.every((dev, i) =>
        dev.id === b[i].id && dev.name === b[i].name &&
        dev.desc === b[i].desc && dev.isDefault === b[i].isDefault);
}
