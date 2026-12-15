import sys, runpy, tempfile, zipfile, unicodedata
from pathlib import Path
convert=runpy.run_path(sys.argv[1])['convert']
with tempfile.TemporaryDirectory() as d:
    root=Path(d)
    p=root/'시안.zip'
    with zipfile.ZipFile(p,'w') as z:
        z.writestr(unicodedata.normalize('NFD','한글/파일.pdf'),b'Hello')
        z.writestr('.DS_Store',b'x')
    q=convert(p,root)
    assert q.name=='시안_WIN.zip'
    with zipfile.ZipFile(q) as z:
        assert z.namelist()==['한글/파일.pdf']
        assert z.read('한글/파일.pdf')==b'Hello'
    for name in ['CON','../x','a:b']:
        with zipfile.ZipFile(p,'w') as z: z.writestr(name,b'x')
        try: convert(p,root)
        except ValueError: continue
        raise AssertionError(name)
