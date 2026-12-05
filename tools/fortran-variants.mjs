import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
const GF='C:\\Users\\REDMI\\AppData\\Local\\Microsoft\\WinGet\\Packages\\BrechtSanders.WinLibs.POSIX.UCRT_Microsoft.Winget.Source_8wekyb3d8bbwe\\mingw64\\bin\\gfortran.exe';
const SRC='D:\\dev\\Codehub\\BWRE\\code\\fortran';
const ROOT='D:\\dev\\Codehub\\BWRE';
const cases=[['editor','none'],['editor','basic'],['editor','dock'],['maximized','menu'],['maximized','none'],['compact','none'],['compact','activate'],['nested','none'],['nested','nested']];
const variants=[
  ['v_static_O1', ['-static','-O1']],
  ['v_static_O2', ['-static','-O2']],
  ['v_noinline_O2', ['-O2','-fno-inline-functions']],
  ['v_static_O2_novec', ['-static','-O2','-fno-tree-vectorize']],
];
for (const [name,flags] of variants) {
  const b=spawnSync(GF,['-std=f2008','-Wall','-Wextra','-Wno-unused-dummy-argument',...flags,'-o',name+'.exe','bwre_engine.f90','bwre_cli.f90'],{cwd:SRC,encoding:'utf8',maxBuffer:8*1024*1024});
  if (b.status!==0) { console.log('BUILDFAIL '+name+' '+String(b.stderr||'').slice(0,200)); continue; }
  let pass=0, crash=0, mism=0, fails=[];
  for (const [s,e] of cases) {
    const r=spawnSync(SRC+'\\'+name+'.exe',['--scene','spec/scenes/'+s+'.scene',...(e==='none'?[]:['--events','spec/events/'+e+'.events']),'--lang','fortran'],{cwd:ROOT,encoding:'utf8',maxBuffer:16*1024*1024});
    const got=(r.stdout||'').replace(/\r\n/g,'\n').split('\n').map(l=>l.replace(/\s+$/,'')).filter(l=>l.length).filter(l=>!/^BWRE\/1 /.test(l));
    const want=fs.readFileSync(ROOT+'\\spec\\golden\\'+s+'__'+e+'.golden','utf8').trim().split('\n').map(l=>l.replace(/\s+$/,'')).filter(l=>!/^BWRE\/1 /.test(l));
    if (r.status!==0) { crash++; fails.push(s+'__'+e+':CRASH'); }
    else if (JSON.stringify(got)!==JSON.stringify(want)) { mism++; fails.push(s+'__'+e+':MISMATCH'); }
    else pass++;
  }
  console.log(name.padEnd(20),'pass='+pass+'/9 crash='+crash+' mismatch='+mism, fails.join(' '));
}