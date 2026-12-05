import { spawnSync } from 'node:child_process';
const ROOT='D:\\dev\\Codehub\\BWRE';
const cases=[['editor','none'],['editor','basic'],['editor','dock'],['maximized','menu'],['maximized','none'],['compact','none'],['compact','activate'],['nested','none'],['nested','nested']];
for (let round=0; round<10; round++) {
  for (const [s,e] of cases) {
    const r=spawnSync(ROOT+'\\code\\fortran\\bwre_dbg.exe',['--scene','spec/scenes/'+s+'.scene',...(e==='none'?[]:['--events','spec/events/'+e+'.events'])],{cwd:ROOT,encoding:'utf8',maxBuffer:16*1024*1024});
    if (r.status!==0) { console.log('FAIL '+s+'__'+e+' status='+r.status+' signal='+r.signal); console.log('STDERR:['+String(r.stderr||'')+']'); round=99; break; }
  }
}
console.log('done');