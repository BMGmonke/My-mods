from __future__ import annotations
import argparse, json
from pathlib import Path
from . import __version__
from .apk import extract_apk, sha256
from .detect import detect
from .assets import inventory
from .tools import recover_scripts
from .export import write_html_project

def main() -> int:
    parser = argparse.ArgumentParser(prog="unity2html", description="Inspect and recover contents from a Unity APK.")
    parser.add_argument("apk", help="Input APK path")
    parser.add_argument("-o","--output",default="unity2html-output")
    parser.add_argument("--analyze-only",action="store_true",help="Inspect without extracting the full APK")
    parser.add_argument("--max-uncompressed-gb",type=float,default=16)
    args=parser.parse_args()
    apk=Path(args.apk).expanduser().resolve()
    output=Path(args.output).expanduser().resolve()
    if not apk.is_file():
        parser.error(f"APK not found: {apk}")
    extracted=output/"apk"
    print(f"Unity2HTML {__version__}")
    print("[1/5] Extracting APK safely…")
    if args.analyze_only:
        import zipfile
        if not zipfile.is_zipfile(apk): parser.error("Invalid APK archive")
        with zipfile.ZipFile(apk) as z:
            names=[i.filename for i in z.infolist() if not i.is_dir()]
        # APK analysis requires file contents for reliable backend detection.
        parser.error("--analyze-only is not yet supported; run without this flag.")
    try:
        extract_apk(apk,extracted,args.max_uncompressed_gb)
    except (ValueError,OSError) as exc:
        parser.error(str(exc))
    print("[2/5] Detecting Unity version and scripting backend…")
    detected=detect(extracted)
    print("[3/5] Inventorying recoverable assets…")
    assets=inventory(extracted)
    print("[4/5] Collecting script recovery inputs…")
    scripts=recover_scripts(extracted,output/"recovered"/"scripts",detected["backend"])
    report={"tool":"Unity2HTML","version":__version__,"input_apk":apk.name,
            "apk_sha256":sha256(apk),"detection":detected,"assets":assets,
            "script_recovery":scripts,
            "conversion":{"status":"recovery-scaffold","playable_html5":False,
            "reason":"A generic APK cannot be faithfully converted into a browser game without decoding Unity serialization and reconstructing engine/game-specific behavior."}}
    output.mkdir(parents=True,exist_ok=True)
    (output/"report.json").write_text(json.dumps(report,indent=2),encoding="utf-8")
    write_html_project(output,report)
    print("[5/5] Complete")
    print(f"Unity version: {detected['unity_version'] or 'unknown'}")
    print(f"Backend: {detected['backend']}")
    print(f"Report: {output/'report.json'}")
    print(f"HTML report: {output/'web'/'index.html'}")
    return 0
if __name__=="__main__":
    raise SystemExit(main())
