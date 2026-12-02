// The patcher in the browser: Pyodide runs scripts/sources.py (each row's files checked as they are chosen) and
// patcher.make (the game folder from the rows that passed) on the player's files. Nothing is uploaded anywhere.
// app.zip (scripts/make_web.sh) holds our scripts in the repository's layout and the kit (gods.nex, the Fogjaw ident,
// data/attract.gdm). Messages in: {op: "check", row, files: [{name, data}]}, {op: "clear", row}, {op: "build"}.
// Out: {loading}, {ready}, {checked: row, result}, {stage}, {log}, {done, zip, summary}, {error}.
importScripts("https://cdn.jsdelivr.net/pyodide/v0.27.2/full/pyodide.js");

const ready = (async () => {
  postMessage({ loading: "Getting the checker ready: loading Python (the first time it downloads about 15 MB)..." });
  const py = await loadPyodide();
  postMessage({ loading: "Getting the checker ready: loading numpy..." });
  await py.loadPackage("numpy");
  const app = await (await fetch("app.zip", { cache: "no-cache" })).arrayBuffer();   // (an update shows at once)
  py.unpackArchive(app, "zip", { extractDir: "/app" });
  py.setStdout({ batched: (s) => postMessage({ log: s }) });
  py.setStderr({ batched: (s) => postMessage({ log: s }) });
  py.runPython(`
import sys, os, json, shutil, io, zipfile
sys.path.insert(0, "/app/scripts")
sys.path.insert(0, "/app/web")
import sources, picker_make
`);
  postMessage({ ready: true });
  return py;
})();
ready.catch((err) => postMessage({ error: "the checker could not start: " + String(err) }));

let audioReady = false;
async function loadAudio(py) {
  if (audioReady) return;
  postMessage({ stage: "Loading the soundtrack renderers" });
  importScripts("audio/render.js");
  const audio = await createGodsAudio({
    locateFile: name => new URL("audio/" + name, self.location).href,
    print: () => {},  // Munt traces individual MIDI events on stdout. Errors are returned to the row/build.
  });
  function write(path, bytes) {
    const view = bytes.getBuffer("u8");
    try { audio.FS.writeFile(path, view.data); } finally { view.release(); }
  }
  function render(fn, bytes, ...args) {
    write("/input", bytes);
    try {
      const error = fn(...args);
      if (error) throw new Error(audio.UTF8ToString(error));
      return audio.FS.readFile("/output");
    } catch (error) {
      console.error(error.stack); throw error;
    } finally {
      audio.FS.unlink("/input");
      if (audio.FS.analyzePath("/output").exists) audio.FS.unlink("/output");
    }
  }
  py.registerJsModule("gods_audio", {
    spc: (data, seconds) => render(audio._render_spc, data, seconds),
    flac: (data, rate) => render(audio._decode_flac, data, rate),
    roland: data => render(audio._render_roland, data),
    use_roms(control, low, high) {
      write("/control", control); write("/pcm_l", low); write("/pcm_h", high);
    },
  });
  audioReady = true;
}

onmessage = async (e) => {
  const m = e.data;
  let py;
  try {
    py = await ready;
    if (m.op === "check") {
      const dir = `/in/${m.row}`;
      py.runPython(`shutil.rmtree(${JSON.stringify(dir)}, ignore_errors=True); os.makedirs(${JSON.stringify(dir)})`);
      const names = m.files.map((f, i) => {
        const p = `${dir}/${i}`;
        py.FS.writeFile(p, new Uint8Array(f.data));
        return [f.name, p];
      });
      py.globals.set("names_json", JSON.stringify(names));
      const out = py.runPython(`
files = [(n, open(p, "rb").read()) for n, p in json.loads(names_json)]
shutil.rmtree(${JSON.stringify(dir)}, ignore_errors=True)
result = sources.check(${JSON.stringify(m.row)}, files)
del files
json.dumps(result)
`);
      postMessage({ checked: m.row, request: m.request, result: JSON.parse(out) });
    } else if (m.op === "clear") {
      py.runPython(`sources.taken.pop(${JSON.stringify(m.row)}, None) is not None`);
    } else if (m.op === "build") {
      py.globals.set("say", (s) => postMessage({ stage: s }));
      const music = py.runPython('bool(sources.taken.keys() & {"lapc1", "snes", "md"})');
      if (music) await loadAudio(py);
      const out = py.runPython(`
shutil.rmtree("/out", ignore_errors=True)
shutil.copytree("/app/kit/gods", "/out/gods")
def make_game():
    sets = {}
    if sources.taken.keys() & {"lapc1", "snes", "md"}:
        import browser_audio
        sets = browser_audio.build(sources.taken, say)
    summary = sources.make("/out/gods", say=say, sets=sets)
    if sets:
        browser_audio.check_rounding(summary, "/out/gods")
    return summary
summary = make_game()
labels = dict(zip(picker_make.SET_DIRS, picker_make.OPTIONS))
summary["labels"] = [labels[d] for d in summary["installed"]]
summary["checked_picker"] = len(summary["installed"]) == 4
say("zip")
buf = io.BytesIO()
with zipfile.ZipFile(buf, "w", zipfile.ZIP_DEFLATED) as z:
    for root, _, names in os.walk("/out/gods"):
        for n in sorted(names):
            p = os.path.join(root, n)
            z.write(p, os.path.relpath(p, "/out"))
zip_bytes = buf.getvalue()
json.dumps(summary)
`);
      const bytes = py.globals.get("zip_bytes");
      let zip;
      try { zip = bytes.toJs(); } finally {
        bytes.destroy();
        py.runPython('del zip_bytes, buf; shutil.rmtree("/out")');
      }
      postMessage({ done: true, zip, summary: JSON.parse(out) }, [zip.buffer]);
    }
  } catch (err) {
    if (py && m.op === "check") {
      py.runPython(`sources.taken.pop(${JSON.stringify(m.row)}, None) is not None`);
      postMessage({ checked: m.row, request: m.request, result: { status: "bad", verdict: String(err) } });
    } else postMessage({ error: String(err) });
  }
};
