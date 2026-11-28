// Usage: node tools/dev/check-lua.cjs <file|dir> ...   Parses .lua files with luaparse (Lua 5.1 / Kahlua-ish). Exit 1 on any error.
const path = require('path');
const fs = require('fs');
const luaparse = require('luaparse')   // npm i --no-save luaparse (in tools/dev);

function walk(p, out) {
  const st = fs.statSync(p);
  if (st.isDirectory()) {
    for (const e of fs.readdirSync(p)) {
      if (e === '.git' || e === 'node_modules') continue;
      walk(path.join(p, e), out);
    }
  } else if (p.endsWith('.lua')) out.push(p);
}

const files = [];
for (const a of process.argv.slice(2)) walk(a, files);
let errors = 0;
for (const f of files) {
  try {
    luaparse.parse(fs.readFileSync(f, 'utf8'), { luaVersion: '5.1', comments: false });
  } catch (e) {
    errors++;
    console.log(`ERROR ${f}: ${e.message}`);
  }
}
console.log(`${files.length} files checked, ${errors} errors`);
process.exit(errors ? 1 : 0);
