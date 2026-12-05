import { spawnSync } from 'node:child_process';
const R='D:\\dev\\Codehub\\BWRE\\code\\fortran';
const GF='C:\\Users\\REDMI\\AppData\\Local\\Microsoft\\WinGet\\Packages\\BrechtSanders.WinLibs.POSIX.UCRT_Microsoft.Winget.Source_8wekyb3d8bbwe\\mingw64\\bin\\gfortran.exe';
function build(out, extra) {
  const args=['-std=f2008','-O2','-Wall','-Wextra','-Wno-unused-dummy-argument',...extra,'-o',out,'bwre_engine.f90','bwre_cli.f90'];
  const r=spawnSync(GF,args,{cwd:R,encoding:'utf8',maxBuffer:8*1024*1024});
  console.log('BUILD '+out+' rc='+r.status);
  if (r.status!==0) console.log(String(r.stdout||'').slice(-1200)+String(r.stderr||'').slice(-1200));
  return r.status;
}
build('bwre_bigstack.exe',['-Wl,--stack,67108864']);