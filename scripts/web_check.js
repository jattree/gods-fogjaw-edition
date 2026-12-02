// The patcher page in headless Chromium (scripts/web_check.sh runs it): what each row lists, each row with a wrong
// file, zips, the right files, an ST-only build and a full one (OUT/build_st.zip, OUT/build_all.zip). Prints PASS or
// FAIL.   node web_check.js URL REPO OUT     (playwright-core on NODE_PATH; CHROMIUM = the browser to drive)
const { chromium } = require("playwright-core");
const fs = require("fs"), path = require("path");
const [, , PAGE, G, S] = process.argv;
const ls = (d, ext) => fs.readdirSync(d).filter(f => f.endsWith(ext)).sort().map(f => path.join(d, f));
const F = {
  st1: G + "/out/zip/Gods (Disk 1 of 2).stx", st2: G + "/out/zip/Gods (Disk 2 of 2).stx",
  am1: G + "/music/amiga/target/Gods (Europe) (Disk 1).ipf", am2: G + "/music/amiga/target/Gods (Europe) (Disk 2).ipf",
  spc: ls(G + "/music/console/target/snes", ".spc"), flac: ls(G + "/music/console/target/md", ".flac"),
  dos: [G + "/music/dos/target/disk01.img", G + "/music/dos/out/munt/cm32l.zip"],
};
let fails = 0;
const ok = (c, msg) => { console.log((c ? "ok   " : "FAIL ") + msg); if (!c) fails++; };
(async () => {
  const b = await chromium.launch({ executablePath: process.env.CHROMIUM || "/usr/bin/chromium", headless: true });
  const ctx = await b.newContext({ acceptDownloads: true, viewport: { width: 900, height: 1200 } });
  const p = await ctx.newPage();
  const errs = []; p.on("pageerror", e => errs.push(String(e))); p.on("console", m => { if (m.type() === "error") errs.push(m.text()); });
  await p.goto(PAGE);
  await p.waitForFunction(() => document.querySelector("#ready").textContent.includes("is ready"), null, { timeout: 180000 });
  // the lists, before anything is chosen
  await p.locator("#row-st1 .look summary").click();
  await p.waitForSelector("#row-st1 ul.known li");
  const lists = await p.$$eval("ul.known", us => us.map(u => [...u.querySelectorAll("li")].map(li => [li.dataset.md5, li.className, li.textContent])));
  ok(lists.length === 6 && lists.map(l => l.length).join() === "2,2,3,14,16,13", "every row lists what it looks for (2,2,3,14,16,13): " + lists.map(l => l.length).join());
  ok(lists[0][0][2].includes("Gods (Disk 1 of 2).stx") && lists[0][0][2].includes("b32359ed10e1e1eea80e978185c5a671"), "row 1 lists the .stx with its MD5");
  ok(lists[4].filter(l => !l[1].includes("hidden")).length === 3, "row 5 shows the first 3 of 16");
  await p.click("#row-snes .look summary");
  await p.click("#row-snes button.more");
  ok((await p.$$eval("#row-snes ul.known li:not(.hidden)", l => l.length)) === 16, "row 5 opens all 16 in place");
  const put = async (row, files) => {
    await p.setInputFiles("#row-" + row + " input[type=file]:not([webkitdirectory])", files);
    await p.waitForFunction(r => !document.querySelector("#row-" + r + " .v.busy") && document.querySelector("#row-" + r + " .res .v"), row, { timeout: 300000 });
    return { text: await p.textContent("#row-" + row + " .res"), cls: await p.getAttribute("#row-" + row, "class") };
  };
  // wrong files: refused, named, red
  const wrong = [["st1", F.st2, "this is ST disk 2"], ["st2", F.st1, "this is ST disk 1"], ["am1", F.am2, "the Amiga's disk 2"],
                 ["am1", F.st1, "this is ST disk 1"], ["st1", S + "/notes.txt", "not a Gods file"], ["lapc1", F.spc[0], "SNES Gods SPC"],
                 ["snes", F.flac[8], "Mega Drive Gods FLAC"], ["md", F.st1, "this is ST disk 1"]];
  for (const [row, f, want] of wrong) {
    const r = await put(row, f);
    ok(r.cls.includes("bad") && r.text.includes(want), `${row} with ${path.basename(f)}: refused, "${want}"`);
  }
  ok(await p.isDisabled("#go"), "build stays off with wrong files in rows 1 and 2");
  // zips: both ST disks in one zip, for row 2 (row 2 takes disk 2, names disk 1); raw .st in a zip
  let r = await put("st2", S + "/both.zip");
  ok(r.cls.includes("ok") && r.text.includes("Recognised: ST disk 2") && r.text.includes("this is ST disk 1 (row 1)"), "row 2 with a zip of both disks: takes disk 2, names disk 1");
  r = await put("st2", S + "/st_raw.zip");
  ok(r.cls.includes("ok") && r.text.includes("raw .st"), "row 2 with a zip holding raw .st: recognised, tested dump");
  // right files
  r = await put("st1", F.st1); ok(r.cls.includes("ok") && r.text.includes("It matches"), "row 1: ST disk 1 .stx, tested dump");
  ok((await p.$$eval("#row-st1 ul.known li.y", l => l.map(x => x.textContent))).join().includes("Gods (Disk 1 of 2).stx"), "row 1: the .stx line is ticked");
  r = await put("st2", F.st2); ok(r.cls.includes("ok") && r.text.includes("It matches"), "row 2: ST disk 2 .stx, tested dump");
  ok(!(await p.isDisabled("#go")), "build button on with rows 1 and 2");
  // build 1: ST only
  const build = async (name) => {
    await p.click("#go");
    await p.waitForSelector("#save, #result .bad", { timeout: 1800000 });
    if (!(await p.locator("#save").count())) throw new Error(await p.innerText("#result"));
    const [dl] = await Promise.all([p.waitForEvent("download"), p.click("#save")]);
    await dl.saveAs(S + "/" + name + ".zip");
    const stages = await p.$$eval("#stages li", l => l.map(x => x.className + " " + x.textContent));
    return { stages, result: await p.textContent("#result") };
  };
  let res = await build("build_st");
  console.log("   " + res.stages.join("\n   ")); console.log("   " + res.result.slice(0, 300));
  ok(res.stages.every(s => s.startsWith("done")), "ST build: every stage done");
  ok(res.result.includes("36 checked. 36 match the release exactly."), "ST build matches every reference checksum");
  // the rest
  r = await put("am1", F.am1); ok(r.cls.includes("ok") && r.text.includes("It matches"), "row 3: Amiga disk 1 .ipf, tested dump");
  r = await put("lapc1", F.dos[0]); ok(r.text.includes("8 of 11 files found"), "DOS image supplies the eight music banks");
  r = await put("lapc1", F.dos[1]); ok(r.cls.includes("ok") && r.text.includes("All 11 files found"), "row 4: disk01.img + cm32l.zip, all 11");
  r = await put("snes", F.spc); ok(r.cls.includes("ok") && r.text.includes("All 16 files found"), "row 5: 16 SPCs");
  r = await put("md", F.flac); ok(r.cls.includes("ok") && r.text.includes("All 13 files found"), "row 6: 13 FLACs");
  ok((await p.$$eval("#row-md ul.known li.y", l => l.length)) === 13, "row 6: all 13 lines ticked");
  ok((await p.$$eval("#row-lapc1 ul.known li.y", l => l.length)) >= 12, "row 4: disk01.img, its 8 banks and the 3 ROMs ticked");
  ok((await p.$$eval("#row-snes ul.known li.y", l => l.length)) === 16, "row 5: all 16 lines ticked");
  const plan = await p.textContent("#will");
  ok(["Amiga sound effects", "Roland", "SNES", "Mega Drive"].every(s => plan.includes(s)), "build includes every selected set");
  ok(!(await p.locator("#save").count()), "changing the sources removes the previous ZIP");
  res = await build("build_all");
  console.log("   " + res.stages.join("\n   ")); console.log("   " + res.result.slice(0, 400));
  ok(res.stages.every(s => s.startsWith("done")), "full build: every stage done");
  ok(res.result.includes("Soundtracks in the game: AMIGA, ROLAND, SUPER NINTENDO, MEGA DRIVE."), "full build lists all four soundtracks");
  ok(!res.result.includes("different SHA-256") && !res.result.includes("These differ"), "no unrecognised output checksums");
  await p.screenshot({ path: S + "/matrix.png", fullPage: true });
  ok(errs.length === 0, "no page errors (" + errs.join("; ") + ")");
  await b.close();
  console.log(fails ? "FAIL (" + fails + ")" : "PASS");
  process.exit(fails ? 1 : 0);
})().catch(e => { console.error("FAILED " + e); process.exit(1); });
