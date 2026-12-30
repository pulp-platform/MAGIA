# Author: Luca Balboni, Fondazione Chips-IT
"""sshow.py <OLD|NEW> <seed> [sn.py options] [vcd=file] [tail=n]: shrink one program and print its bus trace"""
import os, sys, random, subprocess, sn
os.makedirs(sn.T, exist_ok=True); v, seed = sys.argv[1], int(sys.argv[2]); o = dict(x.split('=', 1) for x in sys.argv[3:])
_, x, p, plus = sn.one((v, seed, o)); print(x); print('\n'.join(p[:-1])); b = f'{sn.T}/{v}{seed}'
if x:
    e = f'{sn.D}/obj_{v}{"_vcd" if "vcd" in o else ""}/Vtb'
    t = subprocess.run([e, f'+hex={b}.hex', f'+l1hex={b}.l1', '+timeout=20000', '+trace'] + plus + ([f'+vcd={o["vcd"]}'] if 'vcd' in o else []), stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True, cwd=sn.T).stdout.splitlines()
    n = int(o.get('tail', 60)); q = []
    for l in t:
        if ' PC ' in l and q and q[-1].split()[-2:] == l.split()[-2:]: q[-1] = l
        else: q.append(l)
    print('\n'.join(q[-n:])); print(subprocess.run(['llvm-objdump', '-d', b + '.elf'], capture_output=True, text=True).stdout[:int(o.get('dis', 0))])
