// Usage: node tools/dev/check-lua.cjs <file|dir> ...   Parses .lua files with luaparse (Lua 5.1 / Kahlua-ish). Exit 1 on any error.
// Also enforces the Lua 5.1 compiler limits Kahlua inherits and the fengari mock VM (Lua 5.3) does not:
// at most 200 active locals and 60 upvalues per function. Over either, the real game refuses to load the file.
const path = require('path');
const fs = require('fs');
const luaparse = require('luaparse')   // npm i --no-save luaparse (in tools/dev);

const MAX_LOCALS = 200, MAX_UPVALUES = 60;

function walk(p, out) {
  const st = fs.statSync(p);
  if (st.isDirectory()) {
    for (const e of fs.readdirSync(p)) {
      if (e === '.git' || e === 'node_modules') continue;
      walk(path.join(p, e), out);
    }
  } else if (p.endsWith('.lua')) out.push(p);
}

// Scope analysis: each function keeps a block stack of declared names; an identifier that resolves to a local of
// an enclosing function is an upvalue of every function between there and here.
function limits(ast) {
  const problems = [];
  const fnStack = [];   // { name, line, blocks: [Set], active: n, maxActive: n, upvalues: Set }
  function declare(name) {
    const f = fnStack[fnStack.length - 1];
    f.blocks[f.blocks.length - 1].add(name);
    f.active++;
    if (f.active > f.maxActive) f.maxActive = f.active;
  }
  function resolve(name) {
    for (let i = fnStack.length - 1; i >= 0; i--) {
      const f = fnStack[i];
      for (let b = f.blocks.length - 1; b >= 0; b--) {
        if (f.blocks[b].has(name)) {
          for (let j = i + 1; j < fnStack.length; j++) fnStack[j].upvalues.add(name + '@' + i);
          return;
        }
      }
    }
  }
  function block(body, pre) {
    const f = fnStack[fnStack.length - 1];
    f.blocks.push(new Set());
    const before = f.active;
    if (pre) pre();
    for (const s of body || []) visit(s);
    f.blocks.pop();
    f.active = before;
  }
  function func(node, name) {
    fnStack.push({ name, line: node.loc ? node.loc.start.line : 0, blocks: [new Set()], active: 0, maxActive: 0, upvalues: new Set() });
    for (const p of node.parameters || []) if (p.type === 'Identifier') declare(p.name);
    block(node.body);
    const f = fnStack.pop();
    if (f.maxActive > MAX_LOCALS) problems.push(`${f.name} (line ${f.line}): ${f.maxActive} active locals > ${MAX_LOCALS}`);
    if (f.upvalues.size > MAX_UPVALUES) problems.push(`${f.name} (line ${f.line}): ${f.upvalues.size} upvalues > ${MAX_UPVALUES}`);
  }
  function visit(n) {
    if (!n || typeof n !== 'object') return;
    if (Array.isArray(n)) { n.forEach(visit); return; }
    switch (n.type) {
      case 'Identifier': resolve(n.name); return;
      case 'LocalStatement':
        (n.init || []).forEach(visit);
        n.variables.forEach(v => declare(v.name));
        return;
      case 'FunctionDeclaration': {
        if (n.isLocal && n.identifier) { declare(n.identifier.name); func(n, n.identifier.name); return; }
        if (n.identifier) visit(n.identifier);
        const nm = n.identifier ? (n.identifier.name || (n.identifier.identifier && n.identifier.identifier.name) || 'function') : 'function';
        func(n, nm);
        return;
      }
      case 'DoStatement': block(n.body); return;
      case 'WhileStatement': visit(n.condition); block(n.body); return;
      case 'RepeatStatement': block(n.body); visit(n.condition); return;
      case 'IfStatement': for (const c of n.clauses) { visit(c.condition); block(c.body); } return;
      case 'ForNumericStatement':
        visit(n.start); visit(n.end); visit(n.step);
        block(n.body, () => { declare('(for)'); declare('(for)'); declare('(for)'); declare(n.variable.name); });
        return;
      case 'ForGenericStatement':
        (n.iterators || []).forEach(visit);
        block(n.body, () => { declare('(for)'); declare('(for)'); declare('(for)'); n.variables.forEach(v => declare(v.name)); });
        return;
      case 'MemberExpression': visit(n.base); return;   // a.b: only a is a name
      case 'TableKeyString': visit(n.value); return;
      default:
        for (const k of Object.keys(n)) if (k !== 'loc' && k !== 'range') visit(n[k]);
    }
  }
  fnStack.push({ name: 'main chunk', line: 1, blocks: [new Set()], active: 0, maxActive: 0, upvalues: new Set() });
  for (const s of ast.body) visit(s);
  const main = fnStack.pop();
  if (main.maxActive > MAX_LOCALS) problems.push(`main chunk: ${main.maxActive} active locals > ${MAX_LOCALS}`);
  return problems;
}

const files = [];
for (const a of process.argv.slice(2)) walk(a, files);
let errors = 0;
for (const f of files) {
  try {
    const ast = luaparse.parse(fs.readFileSync(f, 'utf8'), { luaVersion: '5.1', comments: false, locations: true });
    for (const p of limits(ast)) { errors++; console.log(`ERROR ${f}: ${p}`); }
  } catch (e) {
    errors++;
    console.log(`ERROR ${f}: ${e.message}`);
  }
}
console.log(`${files.length} files checked, ${errors} errors`);
process.exit(errors ? 1 : 0);
