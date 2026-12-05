import { spawnSync } from 'node:child_process';
const R='D:\\dev\\Codehub\\BWRE\\code\\fortran\\';
let fails=0;
for (let i=0;i<12;i++) {
  const r=spawnSync(R+'bwre_dbg.exe',['--scene','spec/scenes/compact.scene','--lang','fortran'],{cwd:'D:\\dev\\Codehub\\BWRE',encoding:'utf8',maxBuffer:8*1024*1024});
  if (r.status!==0) { fails++; console.log('i='+i+' status='+r.status+' signal='+r.signal+' err='+String(r.error&&r.error.message)+' stderr=['+String(r.stderr||'')+']'); break; }
}
console.log('fails='+fails);