from pathlib import Path
import subprocess
source=Path('../soot/soot.d').read_text(encoding='utf8')
hook='shadow();diagnose(frame,time);'
assert source.count(hook)==1
source=source.replace('double time=-.6;', '''auto velocity=File("velocity.bin","wb");
    auto vout=new float[3*N];
    double time=-.6;''').replace(hook,hook+'''
        foreach(n;0..N)static foreach(k;0..3)
            vout[3*n+k]=solid[n]?0:cast(float)(gasTime*grid[n][k+1]/grid[n][R]);
        velocity.rawWrite(vout);
        velocity.flush();''')
Path('solver.d').write_text(source,encoding='utf8')
subprocess.run(['dmd','-m64','-O','-inline','-run','solver.d'],check=True)
