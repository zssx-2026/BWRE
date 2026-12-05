import fs from 'node:fs';
const R='D:\\dev\\Codehub\\BWRE\\';
const cases=[['editor','none'],['editor','basic'],['editor','dock'],['maximized','menu'],['maximized','none'],['compact','none'],['compact','activate'],['nested','none'],['nested','nested']];
for (const [s,e] of cases) {
  const golden=fs.readFileSync(R+'spec/golden/'+s+'__'+e+'.golden','utf8').trim().split('\n');
  const sc=fs.readFileSync(R+'spec/scenes/'+s+'.scene','utf8');
  const ev=fs.readFileSync(R+'spec/scenes/'+s+'.scene','utf8');
  const hit=+(sc.split('\n').find(l=>l.startsWith('hits'))||'hits 0').split(' ')[1]||0;
  const ntab=+((sc.split('\n').find(l=>l.startsWith('tabs'))||'tabs 0').split(' ')[1])||0;
  console.log(s.padEnd(10),'ntab='+ntab,'nhit='+hit,'goldenLines='+golden.length,'MAXLINES=768','used=',2+golden.length-1,'over?',(2+golden.length-1)>768);
}