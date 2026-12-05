import { spawnSync } from 'node:child_process';
const GF='C:\\Users\\REDMI\\AppData\\Local\\Microsoft\\WinGet\\Packages\\BrechtSanders.WinLibs.POSIX.UCRT_Microsoft.Winget.Source_8wekyb3d8bbwe\\mingw64\\bin\\gfortran.exe';
const R='D:\\dev\\Codehub\\BWRE\\code\\fortran';
const variants=[
  ['v_noguard','-fno-stack-protector'],
  ['v_O0','-O0'],
  ['v_O0_noguard','-O0 -fno-stack-protector'],
];
for (const [name,...extra] of variants) {
  const args=['-std=f2008',...extra,'-o',name+'.exe','bwre_engine.f90','bwre_cli.f90'];
  const b=spawnSync(GF,args,{cwd:R,encoding:'utf8',maxBuffer:8*1024*1024});
  console.log('BUILD '+name+' rc='+b.status, String(b.stderr||'').slice(0,300));
}