#!/bin/bash
tail -6 /tmp/toolchain5.log 2>/dev/null
if [ -e /tmp/bwre-toolchain.done ]; then echo MARKER=YES; else echo MARKER=NO; fi
cd /mnt/d/dev/Codehub/BWRE || exit 1
mkdir -p /tmp/fv
cp code/fortran/bwre_engine.f90 code/fortran/bwre_cli.f90 /tmp/fv/
cd /tmp/fv
gfortran --version | head -1
gfortran -std=f2008 -O2 -o bwre_wsl bwre_engine.f90 bwre_cli.f90 2>&1 | head -20
BRC=$?
echo BUILD_RC=$BRC
cd /mnt/d/dev/Codehub/BWRE
p=0
for c in editor__none editor__basic editor__dock maximized__menu maximized__none compact__none compact__activate nested__none nested__nested; do
  sc=${c%%__*}; ev=${c##*__}
  if [ "$ev" = none ]; then
    /tmp/fv/bwre_wsl --scene spec/scenes/$sc.scene --lang fortran > /tmp/o.txt 2>/tmp/e.txt
  else
    /tmp/fv/bwre_wsl --scene spec/scenes/$sc.scene --events spec/events/$ev.events --lang fortran > /tmp/o.txt 2>/tmp/e.txt
  fi
  rc=$?
  tail -n +2 /tmp/o.txt > /tmp/o2.txt
  tail -n +2 spec/golden/$c.golden > /tmp/g2.txt
  if [ $rc -eq 0 ] && diff -q /tmp/o2.txt /tmp/g2.txt >/dev/null; then p=$((p+1)); else echo "FAIL $c rc=$rc"; head -3 /tmp/e.txt; fi
done
echo WSL_PASS=$p/9