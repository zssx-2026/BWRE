import { spawnSync } from 'node:child_process';
import fs from 'node:fs';
const ROOT='D:\\dev\\Codehub\\BWRE';
const cases=[['editor','none'],['editor','basic'],['editor','dock'],['maximized','menu'],['maximized','none'],['compact','none'],['compact','activate'],['nested','none'],['nested','nested']];
function test(ex, rounds) {
  let worst=99, det=new Set();
  for (let r=0;r<rounds;r++) {
    let pass=0; const f=[];
    for (const [s,e] of cases) {
      const res=spawnSync(ROOT+'\\code\\fortran\\'+ex,['--scene','spec/scenes/'+s+'.scene',...(e==='none'?[]:['--events','spec/events/'+e+'.events']),'--lang','fortran'],{cwd:ROOT,encoding:'utf8',maxBuffer:16*1024*1024});
      const got=(res.stdout||'').replace(/\r\n/g,'\n').split('\n').map(l=>l.replace(/\s+$/,'')).filter(l=>l.length).filter(l=>!/^BWRE\/1 /.test(l));
      const want=fs.readFileSync(ROOT+'\\spec\\golden\\'+s+'__'+e+'.golden','utf8').trim().split('\n').map(l=>l.replace(/\s+$/,'')).filter(l=>!/^BWRE\/1 /.test(l));
      if (res.status===0 && JSON.stringify(got)===JSON.stringify(want)) pass++; else { f.push(s+'__'+e); det.add(s+'__'+e); }
    }
    worst=Math.min(worst,pass);
  }
  console.log(ex.padEnd(22), 'worst='+worst+'/9', 'distinctFail='+(det.size? [...det].join(','):'none'));
}
for (const ex of ['bwre_dbg.exe','v_noguard.exe','v_O0.exe']) test(ex, 6);