# Packs the framework and the example. Usage: pack.py <this folder>
import zipfile, sys, os
root = sys.argv[1]; os.makedirs(root + '/build', exist_ok=True)
for name, mod in (('BoltActionFramework', root + '/mod'), ('BoltExample', root + '/example/mod'), ('BoltExampleM28', root + '/example-m28/mod')):
    with zipfile.ZipFile(f'{root}/build/{name}.vmz', 'w', zipfile.ZIP_DEFLATED) as z:
        for d, _, fs in os.walk(mod):
            for f in sorted(fs): p = os.path.join(d, f); z.write(p, os.path.relpath(p, mod).replace(os.sep, '/'))
        z.write(root + '/LICENSE', ('BoltAction' if name == 'BoltActionFramework' else name) + '/LICENSE.txt')
    with zipfile.ZipFile(f'{root}/build/{name}.vmz') as z:
        assert z.testzip() is None; print(name, [i.filename for i in z.infolist()])
