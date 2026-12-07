# 모듈 지도 만들기 (2026-12-07 사용자 요청: 프로그램 구성을 그림으로 보고, 모듈별로 수정을 시킬 수 있게)
#   python tools/make_architecture.py          # docs/architecture.md · architecture.html · architecture.json 을 새로 만든다
#   python tools/make_architecture.py --check  # 만들지 않고 검사만 (모듈에 안 든 파일, 규칙 위반)
# 모듈 정의는 tools/modules.json (사람이 고친다). 나머지(파일 목록·줄 수·참조·데이터·테스트)는 코드에서 읽는다.
# 참조 = 파일 안에 다른 파일의 class_name 이나 res://scripts/... 경로가 나오는 것 (주석은 뺀다).
import fnmatch
import html
import json
import os
import re
import sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
SCRIPTS = os.path.join(ROOT, "scripts")
TESTS = os.path.join(ROOT, "tests")
DOCS = os.path.join(ROOT, "docs")


def read(path):
    with open(path, encoding="utf-8") as f:
        return f.read()


def strip_comments(src):
    # 문자열 안의 # 는 드물어 그대로 둔다 (참조 찾기용이라 조금 틀려도 된다)
    return re.sub(r"#[^\n]*", "", src)


def doc_line(src):
    lines = [l[2:].strip() for l in src.splitlines() if l.startswith("##")]
    text = " ".join(lines)
    return text[:200]


def load_scripts():
    files = {}
    for d, _, names in os.walk(SCRIPTS):
        for n in sorted(names):
            if n.endswith(".gd"):
                p = os.path.join(d, n)
                rel = os.path.relpath(p, SCRIPTS).replace("\\", "/")
                files[rel] = read(p)
    return files


def class_map(files):
    cls = {}
    for rel, src in files.items():
        m = re.search(r"^class_name\s+(\w+)", src, re.M)
        if m:
            cls[m.group(1)] = rel
    # 오토로드는 class_name 이 없고 이름으로 부른다 (project.godot)
    cls.setdefault("EventBus", "autoload/event_bus.gd")
    cls.setdefault("GameManager", "autoload/game_manager.gd")
    return cls


def refs_of(src, cls, self_rel=None):
    body = strip_comments(src)
    out = {}
    for c, f in cls.items():
        if f == self_rel:
            continue
        n = len(re.findall(r"\b%s\b" % re.escape(c), body))
        if n:
            out[f] = out.get(f, 0) + n
    for m in re.finditer(r'res://scripts/([^"\']+\.gd)', body):
        f = m.group(1)
        if f != self_rel:
            out[f] = out.get(f, 0) + 1
    return out


def main():
    # 한국어 Windows 콘솔(cp949)이 못 쓰는 글자(—)는 ? 로
    if hasattr(sys.stdout, "reconfigure"):
        sys.stdout.reconfigure(errors="replace")
    check_only = "--check" in sys.argv
    spec = json.loads(read(os.path.join(ROOT, "tools", "modules.json")))
    modules = spec["modules"]
    by_id = {m["id"]: m for m in modules}
    layer_of = {m["id"]: m["layer"] for m in modules}
    files = load_scripts()
    cls = class_map(files)

    # 1) 파일 → 모듈 (처음 맞는 패턴의 모듈)
    owner = {}
    unassigned = []
    for rel in files:
        for m in modules:
            if any(fnmatch.fnmatch(rel, pat) for pat in m["files"]):
                owner[rel] = m["id"]
                break
        else:
            unassigned.append(rel)

    # 2) 참조·데이터
    file_refs = {rel: refs_of(src, cls, rel) for rel, src in files.items()}
    edges = {}  # (a, b) -> 참조하는 파일 쌍 수
    for rel, refs in file_refs.items():
        a = owner.get(rel)
        for f in refs:
            b = owner.get(f)
            if a and b and a != b:
                edges[(a, b)] = edges.get((a, b), 0) + 1
    data_of = {m["id"]: set() for m in modules}
    for rel, src in files.items():
        if rel in owner:
            for d in re.findall(r'res://(data/[^"\'%]+)', src):
                data_of[owner[rel]].add(d.rstrip("/"))

    # 3) 규칙 검사: 시뮬레이션·지휘·뼈대 코드가 화면(screen 층) 파일을 참조하면 안 된다 (CLAUDE.md 코드 규칙 3)
    violations = []
    for rel, refs in file_refs.items():
        a = owner.get(rel)
        if not a or layer_of[a] == "screen":
            continue
        for f in refs:
            b = owner.get(f)
            if b and layer_of[b] == "screen":
                violations.append((rel, f))

    # 4) 테스트 → 모듈: 이름 낱말(키워드)이 가장 길게 맞는 모듈, 없으면 가장 많이 참조하는 모듈 (뼈대 M0 제외)
    overrides = spec.get("test_overrides", {})
    tests_of = {m["id"]: [] for m in modules}
    test_files = sorted(n for n in os.listdir(TESTS) if n.endswith(".gd") and (n.startswith("test_") or n.startswith("ui_")) and n != "test_suite.gd")
    for n in test_files:
        name = n[:-3]
        if n in overrides:
            tests_of[overrides[n]].append(n)
            continue
        token = "_" + (name[5:] if name.startswith("test_") else name) + "_"
        best, best_len = None, 0
        for m in modules:
            for kw in m.get("keywords", []):
                hit = (kw.endswith("_") and name.startswith(kw)) or ("_" + kw) in token
                if hit and len(kw) > best_len:
                    best, best_len = m["id"], len(kw)
        if best is None:
            refs = refs_of(read(os.path.join(TESTS, n)), cls)
            score = {}
            for f, c in refs.items():
                b = owner.get(f)
                if b and b != "M0":
                    score[b] = score.get(b, 0) + c
            best = max(score, key=score.get) if score else "M0"
        tests_of[best].append(n)

    # 보고
    if unassigned:
        print("모듈에 안 든 스크립트 (tools/modules.json 에 넣을 것):")
        for r in unassigned:
            print("  ", r)
    if violations:
        print("규칙 위반 의심 — 화면이 아닌 코드가 화면 파일을 참조:")
        for a, b in violations:
            print("  ", a, "→", b)
    if check_only:
        sys.exit(1 if unassigned or violations else 0)

    # 5) 모듈별 정리
    info = []
    for m in modules:
        mid = m["id"]
        fl = sorted((r for r, o in owner.items() if o == mid))
        lines = sum(files[r].count("\n") + 1 for r in fl)
        uses = sorted(((b, n) for (a, b), n in edges.items() if a == mid), key=lambda t: -t[1])
        used_by = sorted(((a, n) for (a, b), n in edges.items() if b == mid), key=lambda t: -t[1])
        info.append({
            "id": mid, "layer": m["layer"], "name": m["name"], "does": m["does"],
            "files": [{"path": "scripts/" + r, "lines": files[r].count("\n") + 1,
                       "class": next((c for c, f in cls.items() if f == r), ""), "doc": doc_line(files[r])} for r in fl],
            "lines": lines,
            "data": sorted(data_of[mid]),
            "tests": [t for t in tests_of[mid] if t.startswith("test_")],
            "screen_checks": [t for t in tests_of[mid] if t.startswith("ui_")],
            "uses": [{"id": b, "refs": n} for b, n in uses],
            "used_by": [{"id": a, "refs": n} for a, n in used_by],
        })
    out = {"generated_by": "tools/make_architecture.py", "layers": spec["layers"], "modules": info,
           "violations": [{"from": "scripts/" + a, "to": "scripts/" + b} for a, b in violations],
           "unassigned": ["scripts/" + r for r in unassigned]}
    with open(os.path.join(DOCS, "architecture.json"), "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, indent=1)
    write_md(out)
    write_html(out)
    print("만듦: docs/architecture.md · architecture.html · architecture.json — 모듈 %d개, 스크립트 %d개, 테스트 %d개"
          % (len(info), len(files), len(test_files)))


def write_md(out):
    mods = out["modules"]
    L = []
    L.append("# 프로그램 구성 (모듈 지도)")
    L.append("")
    L.append("> 이 문서는 `python tools/make_architecture.py` 가 코드에서 만든다 — 직접 고치지 말고 `tools/modules.json`(모듈 나누기)을 고친 뒤 다시 실행한다.")
    L.append("> 그림으로 보기: `docs/architecture.html` 을 브라우저로 연다 (상자를 누르면 파일·데이터·테스트가 나온다).")
    L.append("")
    L.append("## 모듈별로 수정 시키는 법")
    L.append("")
    L.append("- 지시 앞에 모듈 번호를 붙인다. 예: **\"M3 방수: 펄싱 물 양을 줄여줘\"**, **\"S2 튜토리얼 안내판을 왼쪽으로\"**.")
    L.append("- Claude 는 그 모듈의 파일·데이터만 먼저 읽고, 그 모듈의 테스트로 확인한다: `powershell -ExecutionPolicy Bypass -File tools/test_quick.ps1 -Module M3`")
    L.append("- 고친 것이 다른 모듈에 닿으면(아래 '쓰는 모듈'·'쓰이는 곳') 그 모듈 테스트도 같이 돌린다.")
    L.append("")
    L.append("## 그림")
    L.append("")
    L.append("화살표 = 왼쪽 모듈이 오른쪽 모듈을 쓴다 (숫자 = 참조하는 파일 쌍 수, 2 이상만). 큰 흐름은 위에서 아래로(화면 → 지휘 → 시뮬레이션 → 뼈대)이고, 꼭 지킬 규칙은 하나다: 화면 층이 아닌 코드는 화면 파일을 참조하지 않는다 (CLAUDE.md 코드 규칙 3 — 생성기가 검사한다). 사건 기록(M11)·SimWorld(M0)처럼 여러 층이 함께 쓰는 것은 위로 가는 선도 있다.")
    L.append("")
    L.append("```mermaid")
    L.append("flowchart TB")
    for layer in out["layers"]:
        L.append('  subgraph %s["%s"]' % (layer["id"], layer["name"]))
        for m in mods:
            if m["layer"] == layer["id"]:
                L.append('    %s["%s %s"]' % (m["id"], m["id"], m["name"]))
        L.append("  end")
    for m in mods:
        for u in m["uses"]:
            if u["refs"] >= 2:
                L.append("  %s -->|%d| %s" % (m["id"], u["refs"], u["id"]))
    L.append("```")
    L.append("")
    L.append("## 모듈 한눈에")
    L.append("")
    L.append("| 번호 | 모듈 | 하는 일 | 파일 | 줄 | 테스트 |")
    L.append("| --- | --- | --- | --- | --- | --- |")
    for m in mods:
        L.append("| %s | %s | %s | %d | %d | %d |" % (m["id"], m["name"], m["does"], len(m["files"]), m["lines"], len(m["tests"])))
    L.append("")
    if out["violations"]:
        L.append("## 규칙 위반 의심 (화면이 아닌 코드가 화면 파일을 참조)")
        L.append("")
        for v in out["violations"]:
            L.append("- `%s` → `%s`" % (v["from"], v["to"]))
        L.append("")
    for m in mods:
        L.append("## %s %s" % (m["id"], m["name"]))
        L.append("")
        L.append(m["does"])
        L.append("")
        L.append("- 쓰는 모듈: " + (", ".join("%s(%d)" % (u["id"], u["refs"]) for u in m["uses"]) or "없음"))
        L.append("- 쓰이는 곳: " + (", ".join("%s(%d)" % (u["id"], u["refs"]) for u in m["used_by"]) or "없음"))
        L.append("- 데이터: " + (", ".join("`%s`" % d for d in m["data"]) or "직접 읽는 파일 없음"))
        L.append("- 테스트: " + (", ".join("`%s`" % t for t in m["tests"]) or "없음"))
        if m["screen_checks"]:
            L.append("- 화면 점검(창 띄움): " + ", ".join("`%s`" % t for t in m["screen_checks"]))
        L.append("")
        L.append("| 파일 | 줄 | 하는 일 |")
        L.append("| --- | --- | --- |")
        for f in m["files"]:
            L.append("| [%s](../%s) | %d | %s |" % (f["path"].replace("scripts/", ""), f["path"], f["lines"], f["doc"].replace("|", "/")[:120]))
        L.append("")
    with open(os.path.join(DOCS, "architecture.md"), "w", encoding="utf-8") as f:
        f.write("\n".join(L))


HTML = """<!DOCTYPE html>
<html lang="ko"><head><meta charset="utf-8"><title>프로그램 구성 — 모듈 지도</title>
<style>
:root{--bg:#f6f7f9;--ink:#1f2933;--mute:#6b7785;--line:#c9d0d8;--card:#fff;
 --screen:#2f6fdb;--command:#c2410c;--sim:#15803d;--core:#6b7280}
*{box-sizing:border-box}body{margin:0;font-family:"Malgun Gothic","Apple SD Gothic Neo",sans-serif;background:var(--bg);color:var(--ink)}
header{padding:18px 24px 8px}h1{margin:0;font-size:22px}header p{margin:6px 0 0;color:var(--mute);font-size:14px;line-height:1.5}
main{display:flex;gap:16px;padding:8px 24px 24px;align-items:flex-start}
#map{flex:1 1 auto;min-width:0;background:var(--card);border:1px solid var(--line);border-radius:10px}
svg{display:block;width:100%;height:auto}
.lane{fill:#f9fafb;stroke:#e5e7eb}.laneTitle{font-size:14px;font-weight:700;fill:#374151}.laneNote{font-size:12px;fill:var(--mute)}
.box rect{stroke-width:2;rx:8;cursor:pointer;fill:#fff}.box text{pointer-events:none}
.box .id{font-size:13px;font-weight:700}.box .nm{font-size:14px;font-weight:700;fill:var(--ink)}.box .sz{font-size:11px;fill:var(--mute)}
.box.dim{opacity:.25}.box.sel rect{stroke-width:4;filter:drop-shadow(0 2px 6px rgba(0,0,0,.25))}
.edge{fill:none;stroke:#9aa5b1;stroke-opacity:.18}.edge.on{stroke-opacity:.95}.edge.out{stroke:#2563eb}.edge.in{stroke:#d97706}
.edge.bad{stroke:#dc2626;stroke-opacity:.9;stroke-dasharray:6 4}
#side{flex:0 0 420px;background:var(--card);border:1px solid var(--line);border-radius:10px;padding:16px;max-height:calc(100vh - 120px);overflow:auto;position:sticky;top:12px}
#side h2{margin:0 0 4px;font-size:18px}#side .does{margin:6px 0 12px;line-height:1.55;font-size:14px}
#side h3{font-size:13px;margin:14px 0 6px;color:#374151}
#side ul{margin:0;padding-left:18px;font-size:13px;line-height:1.55}
#side code{font-family:Consolas,monospace;font-size:12px;background:#f1f3f5;padding:1px 4px;border-radius:4px}
.how{background:#eef4ff;border:1px solid #c7d7fe;border-radius:8px;padding:10px 12px;font-size:13px;line-height:1.6}
.legend{display:flex;gap:14px;flex-wrap:wrap;font-size:12px;color:var(--mute);padding:8px 14px 12px}
.legend span::before{content:"";display:inline-block;width:22px;height:0;border-top:3px solid currentColor;vertical-align:middle;margin-right:6px}
.chip{display:inline-block;margin:2px 4px 2px 0;padding:1px 7px;border-radius:10px;background:#f1f3f5;font-size:12px;cursor:pointer}
.warn{color:#b91c1c}
</style></head><body>
<header><h1>프로그램 구성 — 모듈 지도</h1>
<p>상자 = 모듈, 선 = 쓰는 관계 (위에서 아래로: 화면 → 지휘·규칙 → 시뮬레이션 → 뼈대). 상자를 누르면 그 모듈의 파일·데이터·테스트와 연결이 보입니다.<br>
수정을 맡길 때는 모듈 번호를 붙여 말합니다 — 예: <b>"M3 방수: 펄싱 물 양을 줄여줘"</b>. 이 페이지는 <code>python tools/make_architecture.py</code> 가 코드에서 만듭니다 (__DATE__ 기준).</p></header>
<main><div id="map"><svg id="svg"></svg>
<div class="legend"><span style="color:#2563eb">고른 모듈이 쓰는 곳</span><span style="color:#d97706">고른 모듈을 쓰는 곳</span><span style="color:#dc2626">규칙 위반 의심 (아래 층이 화면을 참조)</span></div></div>
<aside id="side"></aside></main>
<script>
const DATA = __DATA__;
const COLORS = {screen:"#2f6fdb", command:"#c2410c", sim:"#15803d", core:"#6b7280"};
const W = 1320, LANE_H = 150, TOP = 10, LEFT = 178, BH = 74;
let BW = 176;
const svg = document.getElementById("svg");
const NS = "http://www.w3.org/2000/svg";
const pos = {};
function el(tag, attrs, parent){const e=document.createElementNS(NS,tag);for(const k in attrs)e.setAttribute(k,attrs[k]);(parent||svg).appendChild(e);return e;}
const layers = DATA.layers;
const maxN = Math.max(...layers.map(L=>DATA.modules.filter(m=>m.layer===L.id).length));
BW = Math.min(190, (W - LEFT - 20) / maxN - 14);
svg.setAttribute("viewBox", `0 0 ${W} ${TOP + layers.length*LANE_H + 10}`);
const gl = el("g",{}), ge = el("g",{}), gb = el("g",{});
layers.forEach((L,i)=>{
  const y = TOP + i*LANE_H;
  el("rect",{class:"lane",x:6,y:y+4,width:W-12,height:LANE_H-8,rx:10},gl);
  const t = el("text",{class:"laneTitle",x:18,y:y+30},gl); t.textContent = L.name;
  const words = L.note.split(" "); let line="", ly=y+50;
  words.forEach(w=>{ if(line && (line+w).length>12){ const n=el("text",{class:"laneNote",x:18,y:ly},gl); n.textContent=line; ly+=16; line=""; } line+=w+" "; });
  const n=el("text",{class:"laneNote",x:18,y:ly},gl); n.textContent=line;
  const mods = DATA.modules.filter(m=>m.layer===L.id);
  const span = (W - LEFT - 20) / mods.length;
  mods.forEach((m,j)=>{ pos[m.id] = {x: LEFT + span*j + (span-BW)/2, y: y + (LANE_H-BH)/2}; });
});
const bad = new Set(DATA.violations.map(v=>{
  const a = DATA.modules.find(m=>m.files.some(f=>f.path===v.from)), b = DATA.modules.find(m=>m.files.some(f=>f.path===v.to));
  return a&&b ? a.id+">"+b.id : "";}));
const edges = [];
DATA.modules.forEach(m=>m.uses.forEach(u=>{
  const a=pos[m.id], b=pos[u.id]; if(!a||!b) return;
  const x1=a.x+BW/2, y1=a.y+BH, x2=b.x+BW/2, y2=b.y;
  let d;
  if (Math.abs(a.y-b.y) < 1) { const yy=a.y+BH; d=`M${x1},${yy} C${x1},${yy+40} ${x2},${yy+40} ${x2},${yy}`; }
  else if (b.y < a.y) { d=`M${a.x+BW/2},${a.y} C${a.x+BW/2},${a.y-50} ${b.x+BW/2},${b.y+BH+50} ${b.x+BW/2},${b.y+BH}`; }
  else { d=`M${x1},${y1} C${x1},${y1+50} ${x2},${y2-50} ${x2},${y2}`; }
  const p = el("path",{class:"edge"+(bad.has(m.id+">"+u.id)?" bad":""),d,"stroke-width":Math.min(1+u.refs*0.6,7)},ge);
  p.dataset.a=m.id; p.dataset.b=u.id; edges.push(p);
}));
const boxes = {};
DATA.modules.forEach(m=>{
  const p=pos[m.id]; const g=el("g",{class:"box",transform:`translate(${p.x},${p.y})`},gb);
  el("rect",{width:BW,height:BH,stroke:COLORS[m.layer]},g);
  const t1=el("text",{class:"id",x:10,y:20,fill:COLORS[m.layer]},g); t1.textContent=m.id;
  const t2=el("text",{class:"nm",x:10,y:42},g); t2.textContent=m.name;
  const t3=el("text",{class:"sz",x:10,y:62},g); t3.textContent=`파일 ${m.files.length} · ${m.lines.toLocaleString()}줄 · 테스트 ${m.tests.length}`;
  g.addEventListener("click",()=>select(m.id)); boxes[m.id]=g;
});
function esc(s){return String(s).replace(/[&<>]/g,c=>({"&":"&amp;","<":"&lt;",">":"&gt;"}[c]));}
function name(id){const m=DATA.modules.find(x=>x.id===id);return m?m.name:id;}
function select(id){
  const m = DATA.modules.find(x=>x.id===id);
  const near = new Set([id, ...m.uses.map(u=>u.id), ...m.used_by.map(u=>u.id)]);
  for (const k in boxes){ boxes[k].classList.toggle("dim", !near.has(k)); boxes[k].classList.toggle("sel", k===id); }
  edges.forEach(p=>{ const o=p.dataset.a===id, i=p.dataset.b===id; p.classList.toggle("on",o||i); p.classList.toggle("out",o); p.classList.toggle("in",i&&!o); });
  const chips = arr => arr.length ? arr.map(u=>`<span class="chip" onclick="select('${u.id}')">${u.id} ${esc(name(u.id))} · ${u.refs}</span>`).join("") : "없음";
  let h = `<h2 style="color:${COLORS[m.layer]}">${m.id} ${esc(m.name)}</h2><div class="does">${esc(m.does)}</div>`;
  h += `<div class="how">이렇게 맡기세요: <b>"${m.id} ${esc(m.name.split("·")[0])}: (고칠 내용)"</b><br>확인 테스트: <code>tools/test_quick.ps1 -Module ${m.id}</code></div>`;
  h += `<h3>쓰는 모듈 (파일 쌍 수)</h3>${chips(m.uses)}<h3>이 모듈을 쓰는 곳</h3>${chips(m.used_by)}`;
  h += `<h3>파일 ${m.files.length}개 · ${m.lines.toLocaleString()}줄</h3><ul>` + m.files.map(f=>`<li><code>${esc(f.path.replace("scripts/",""))}</code> ${f.lines}줄<br><span style="color:#6b7785">${esc(f.doc.slice(0,110))}</span></li>`).join("") + "</ul>";
  h += `<h3>데이터</h3>` + (m.data.length ? "<ul>"+m.data.map(d=>`<li><code>${esc(d)}</code></li>`).join("")+"</ul>" : "<span style='font-size:13px;color:#6b7785'>코드에서 직접 여는 파일 없음 (다른 모듈을 거쳐 읽음)</span>");
  h += `<h3>테스트 ${m.tests.length}개</h3>` + (m.tests.length ? m.tests.map(t=>`<span class="chip">${esc(t)}</span>`).join("") : "없음");
  if (m.screen_checks.length) h += `<h3>화면 점검 (창 띄움)</h3>` + m.screen_checks.map(t=>`<span class="chip">${esc(t)}</span>`).join("");
  document.getElementById("side").innerHTML = h;
}
function overview(){
  let h = `<h2>모듈 ${DATA.modules.length}개</h2><div class="does">왼쪽 상자를 눌러 자세히 봅니다.</div><ul>`;
  DATA.modules.forEach(m=>{ h += `<li><a href="#" onclick="select('${m.id}');return false">${m.id} ${esc(m.name)}</a> — ${m.files.length}파일</li>`; });
  h += "</ul>";
  if (DATA.violations.length) h += `<h3 class="warn">규칙 위반 의심 ${DATA.violations.length}개</h3><ul>` + DATA.violations.map(v=>`<li><code>${esc(v.from)}</code> → <code>${esc(v.to)}</code></li>`).join("") + "</ul>";
  document.getElementById("side").innerHTML = h;
}
overview();
if (location.hash.length > 1 && boxes[location.hash.slice(1).toUpperCase()]) select(location.hash.slice(1).toUpperCase());
</script></body></html>
"""


def write_html(out):
    import datetime
    page = HTML.replace("__DATA__", json.dumps(out, ensure_ascii=False)).replace("__DATE__", datetime.date.today().isoformat())
    with open(os.path.join(DOCS, "architecture.html"), "w", encoding="utf-8") as f:
        f.write(page)


if __name__ == "__main__":
    main()
