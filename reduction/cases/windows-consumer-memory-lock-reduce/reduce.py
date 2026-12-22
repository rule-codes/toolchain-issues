# One-off: cuts the sources of the stalled module down while the compiler still does not end.
# reduce.py <file with the command line> <work folder>. PATTERN (for a trial elsewhere): keep what prints it instead.
import os, re, shutil, subprocess, sys, time
from concurrent.futures import ThreadPoolExecutor

line = open(sys.argv[1], encoding='utf-8-sig').read().strip()
root = sys.argv[2]
LIMIT, BUDGET, WORKERS = int(os.environ.get('CUT_LIMIT', 12)), int(os.environ.get('BUDGET', 1800)), 4
PATTERN = os.environ.get('PATTERN')
begin = time.time()
build = re.search(r'emit-dependencies-path "?([^"]*?[^"\\/]+\.build)[\\/]', line).group(1)
source = re.search(r'primary-file "?([^"]*?Sources[\\/]Buffer Linked)[\\/]', line).group(1)
line = line.replace(' -frontend -c ', ' -frontend -emit-sil ')
files = {}
for folder, _, names in os.walk(source):
    for name in names:
        if name.endswith('.swift'):
            path = os.path.join(folder, name)
            files[os.path.relpath(path, source)] = open(path, encoding='utf-8').read().replace('\r', '')

def run(worker, files, extra='', limit=LIMIT, command=None):
    place = os.path.join(root, str(worker))
    shutil.rmtree(place, ignore_errors=True)
    for name, text in files.items():
        path = os.path.join(place, 's', name)
        os.makedirs(os.path.dirname(path), exist_ok=True)
        open(path, 'w', encoding='utf-8', newline='\n').write(text)
    os.makedirs(os.path.join(place, 'o'), exist_ok=True)
    text = (command or line).replace(source, os.path.join(place, 's')).replace(build, os.path.join(place, 'o')) + extra
    log = os.path.join(place, 'log')
    with open(log, 'wb') as out:
        process = subprocess.Popen(text, stdout=subprocess.DEVNULL, stderr=out, shell=os.name != 'nt')
        try:
            code = process.wait(limit)
        except subprocess.TimeoutExpired:
            process.kill(); process.wait(); code = None
    printed = open(log, encoding='utf-8', errors='replace').read()
    hang = bool(re.search(PATTERN, printed)) and code == 0 if PATTERN else code is None
    return hang, code, printed

def say(text):
    print(f'[{int(time.time() - begin)}s] {text}', flush=True)

def candidates(files):
    # Whole declarations, largest first; then bodies; then single lines.
    blocks, bodies, lines = [], [], []
    for name, text in files.items():
        rows = text.split('\n')
        for i, row in enumerate(rows):
            if row.strip() and not row.strip().startswith(('#if', '#endif', '@_exported')):
                lines.append((name, i, i + 1, None))
            elif row.strip().startswith('@_exported'):
                lines.append((name, i, i + 1, None))
            if not row.rstrip().endswith('{'): continue
            depth, j = 0, i
            while j < len(rows):
                depth += rows[j].count('{') - rows[j].count('}')
                if depth <= 0: break
                j += 1
            start = i
            while start > 0 and rows[start - 1].strip() and not rows[start - 1].rstrip().endswith(('{', '}')) \
                    and not re.match(r'\s*(#|public import|internal import|import)', rows[start - 1]):
                start -= 1
            blocks.append((name, start, j + 1, None))
            head = ' '.join(rows[start:i + 1])
            if 'func ' in head or 'init' in head:
                bodies.append((name, i + 1, j, '            Swift::fatalError()'))
    size = lambda c: c[1] - c[2]
    return sorted(blocks, key=size) + sorted(bodies, key=size) + lines

def cut(files, candidate):
    name, start, end, new = candidate
    rows = files[name].split('\n')
    if new and rows[start:end] == [new]: return None
    result = dict(files)
    result[name] = '\n'.join(rows[:start] + ([new] if new else []) + rows[end:])
    return result

hang, code, _ = run(0, files)
say(f'baseline in a moved folder: {"hang" if hang else code}')
if not hang: sys.exit()
seen, progress = set(), True
with ThreadPoolExecutor(WORKERS) as pool:
    while progress and time.time() - begin < BUDGET:
        progress = False
        todo = []
        for c in candidates(files):
            new = cut(files, c)
            if new is None: continue
            key = hash(tuple(sorted(new.items())))
            if key in seen: continue
            todo.append((c, new, key))
        for k in range(0, len(todo), WORKERS):
            if time.time() - begin > BUDGET: break
            batch = todo[k:k + WORKERS]
            results = list(pool.map(lambda x: run(x[0], x[1][1])[0], enumerate(batch, 1)))
            seen.update(b[2] for b, r in zip(batch, results) if not r)
            if any(results):
                c, files, _ = batch[results.index(True)]
                say(f'cut {c[0]} {c[1] + 1}-{c[2]}; {sum(t.count(chr(10)) for t in files.values())} lines left')
                progress = True
                break
print('::group::what is left', flush=True)
for name, text in files.items():
    print(f'=== {name}\n{text}')
print('::endgroup::')
hang, code, printed = run(0, files, ' -Xllvm -sil-print-pass-name')
passes = [l for l in printed.split('\n') if 'Run ' in l]
print(f'::notice title=reduced::{"hang" if hang else code}; last pass {passes[-1].strip() if passes else "none"}', flush=True)
for flag in [r' -g(?= )', r' -enable-testing', r' -strict-memory-safety', r' -enable-experimental-feature Lifetimes',
             r' -enable-upcoming-feature \w+', r' -debug-info-format=dwarf -dwarf-version=4', r' -static(?= )',
             r' -package-name buffer', r' -empty-abi-descriptor', r' -enable-anonymous-context-mangled-names']:
    hang, code, _ = run(0, files, command=re.sub(flag, '', line))
    print(f'::notice title=without{flag}::{"hang" if hang else code}', flush=True)
