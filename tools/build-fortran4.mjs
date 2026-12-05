import { spawnSync } from 'node:child_process';
const GF='C:\\Users\\REDMI\\AppData\\Local\\Microsoft\\WinGet\\Packages\\BrechtSanders.WinLibs.POSIX.UCRT_Microsoft.Winget.Source_8wekyb3d8bbwe\\mingw64\\bin\\gfortran.exe';
const R='D:\\dev\\Codehub\\BWRE\\code\\fortran';
const b=spawnSync(GF,['-std=f2008','-O0','-g','-fcheck=all','-Wall','-o','bwre_dbg.exe','bwre_engine.f90','bwre_cli.f90'],{cwd:R,encoding:'utf8',maxBuffer:8*1024*1024});
console.log('BUILD dbg rc='+b.status, String(b.stderr||'').slice(0,500));
let first=true;
for (let i=0;i<12 && first;i++) {
  const r=spawnSync(R+'bwre_dbg.exe',['--scene','spec/scenes/compact.scene','--lang','fortran'],{cwd:R,encoding:'utf8',maxBuffer:8*1024*1024});
  if (r.status!==0) { console.log('DBG exit='+r.status+' stderr: '+String(r.stderr||'').slice(0,600)); first=false; }
  else if (i===11) console.log('12 runs all OK');
}