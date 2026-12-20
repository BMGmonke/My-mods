from __future__ import annotations

import json
from pathlib import Path


def write_html_project(output: Path, report: dict) -> None:
    web = output / "web"
    web.mkdir(parents=True, exist_ok=True)
    (web / "report.json").write_text(json.dumps(report, indent=2), encoding="utf-8")
    (web / "index.html").write_text("""<!doctype html>
<html lang="en">
<head>
<meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1">
<title>Unity2HTML recovery workspace</title>
<style>
:root{color-scheme:dark}*{box-sizing:border-box}body{margin:0;background:#10151f;color:#e8edf5;font:15px system-ui,sans-serif}
header{padding:24px max(20px,calc((100% - 1100px)/2));background:#182235;border-bottom:1px solid #34425a}
h1{margin:0 0 6px;font-size:25px}header p{margin:0;color:#aab8cc}
main{max-width:1100px;margin:auto;padding:22px}nav{display:flex;gap:10px;flex-wrap:wrap;margin-bottom:20px}
nav a,.file{color:#a9d0ff;text-decoration:none}nav a{padding:8px 12px;background:#202c40;border-radius:8px}
section{margin:26px 0}h2{font-size:19px}.grid{display:grid;grid-template-columns:repeat(auto-fill,minmax(190px,1fr));gap:14px}
.card{background:#1a2434;border:1px solid #34425a;border-radius:12px;padding:12px;min-width:0}
.card img{width:100%;height:140px;object-fit:contain;background:#0b1018;border-radius:7px}
.card p{overflow-wrap:anywhere;color:#b9c5d6;font-size:13px}.card audio{width:100%}
pre{white-space:pre-wrap;overflow-wrap:anywhere;background:#0b1018;padding:14px;border-radius:10px;max-height:480px;overflow:auto}
small,.muted{color:#9baac0}.empty{color:#9baac0;padding:10px}
</style>
</head>
<body>
<header><h1>Unity2HTML recovery workspace</h1>
<p>Extracted asset browser and analysis report — not a playable game port.</p></header>
<main>
<nav><a href="#textures">Textures</a><a href="#audio">Audio</a><a href="#models">Models</a>
<a href="#animations">Animations</a><a href="#shaders">Shaders</a><a href="#serialized">Serialized files</a><a href="#report">Report</a></nav>
<div id="summary" class="muted">Loading report…</div>
<section id="textures"><h2>Textures</h2><div class="grid"></div></section>
<section id="audio"><h2>Audio</h2><div class="grid"></div></section>
<section id="models"><h2>Models</h2><div class="grid"></div></section>
<section id="animations"><h2>Animations</h2><div class="grid"></div></section>
<section id="shaders"><h2>Shaders</h2><div class="grid"></div></section>
<section id="serialized"><h2>Unity serialized files</h2><div class="grid"></div></section>
<section id="report"><h2>Analysis report</h2><pre id="json">Loading…</pre></section>
</main>
<script>
const $=s=>document.querySelector(s);
const urlFor=p=>'../apk/'+p.split('/').map(encodeURIComponent).join('/');
function cardFor(path,kind){
 const card=document.createElement('article');card.className='card';
 const name=document.createElement('p');name.textContent=path;card.append(name);
 const url=urlFor(path);
 if(kind==='textures'){
   const img=document.createElement('img');img.loading='lazy';img.src=url;img.alt=path;card.prepend(img);
 }else if(kind==='audio'){
   const audio=document.createElement('audio');audio.controls=true;audio.preload='none';audio.src=url;card.append(audio);
 }else{
   const link=document.createElement('a');link.className='file';link.href=url;link.target='_blank';link.rel='noopener';link.textContent='Open file';card.append(link);
 }
 return card;
}
fetch('./report.json').then(r=>{if(!r.ok)throw Error('HTTP '+r.status);return r.json()}).then(report=>{
 const d=report.detection||{};
 $('#summary').textContent='Unity '+(d.unity_version||'version unknown')+' · '+(d.backend||'backend unknown')+' · '+(d.file_count||0)+' extracted files';
 const categories={textures:'textures',audio:'audio',models:'models',animations:'animations',shaders:'shaders',serialized:'unity_serialized'};
 for(const [section,key] of Object.entries(categories)){
   const grid=document.querySelector('#'+section+' .grid');
   const items=(report.assets||{})[key]||[];
   if(!items.length){const empty=document.createElement('p');empty.className='empty';empty.textContent='No files found.';grid.append(empty)}
   else for(const path of items)grid.append(cardFor(path,section));
 }
 $('#json').textContent=JSON.stringify(report,null,2);
}).catch(error=>{$('#summary').textContent='Could not load report: '+error;$('#json').textContent=String(error)});
</script>
</body></html>""", encoding="utf-8")
