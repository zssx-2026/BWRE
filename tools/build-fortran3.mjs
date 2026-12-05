import { spawnSync } from 'node:child_process';
const GF='C:\\Users\\REDMI\\AppData\\Local\\Microsoft\\WinGet\\Packages\\BrechtSanders.WinLibs.POSIX.UCRT_Microsoft.Winget.Source_8wekyb3d8bbwe\\mingw64\\bin\\gfortran.exe';
const R='D:\\dev\\Codehub\\BWRE\\code\\fortran';
const b=spawnSync(GF,['-std=f2008','-O2','-Wall','-Wextra','-Wno-unused-dummy-argument','-o','bwre.exe','bwre_engine.f90','bwre_cli.f90'],{cwd:R,encoding:'utf8',maxBuffer:8*1024*1024});
console.log('BUILD rc='+b.status, String(b.stdout||'').slice(-600)+String(b.stderr||'').slice(-600));