# Makes a test copy of the FN Ballista that uses the framework instead of its own scripts, to run its tests on.
# Usage: ballista_on_framework.py <a copy of the VostokMods repository> <zip to write>. Not a mod to install.
import zipfile, sys, os, re
repo, out = sys.argv[1:3]; ours = os.path.dirname(os.path.dirname(os.path.abspath(__file__))) + '/mod'; theirs = repo + '/fn-ballista/mod'
CONFIG = """[gd_resource type="Resource" format=3]

[ext_resource type="Script" path="res://BoltAction/BoltConfig.gd" id="1"]

[resource]
script = ExtResource("1")
suppressed_muzzle = 0.94
scope = &"FN_Ballista_Scope"
"""
def rig(t):
    t = t.replace('path="res://FNBallista/HeldRifle.gd"', 'path="res://BoltAction/BoltRifle.gd"')
    t = re.sub(r'\[ext_resource [^\n]*(First|Hand)\.gd" id="\d+"\]\n', '', t).replace('\n\n[node name="FN', '\n[ext_resource type="Resource" path="res://FNBallista/Bolt.tres" id="config"]\n\n[node name="FN', 1)
    blocks = t.split('\n[node '); gone = ('name="First"', 'name="Hand"', 'name="Round"', 'name="Cartridge"')   # the framework adds these
    t = '\n[node '.join(b for b in blocks if not b.startswith(gone))
    t, n = re.subn(r'(\[node name="Bolt" [^\n]*\n(?:[^\n]+\n)*?script = ExtResource\("7"\)\n)', r'\1config = ExtResource("config")\n', t); assert n == 1
    return t
with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as z:
    for base in (ours, theirs):
        for d, _, fs in os.walk(base):
            for f in fs:
                p = os.path.join(d, f); name = os.path.relpath(p, base).replace(os.sep, '/')
                if '__pycache__' in name or name == 'mod.txt' or (base == theirs and name.endswith(('HeldRifle.gd', 'First.gd', 'Hand.gd', 'Stroke.gd'))): continue
                if name.endswith('_Rig.tscn'): z.writestr(name, rig(open(p, encoding='utf-8').read()))
                else: z.write(p, name)
    z.writestr('FNBallista/Bolt.tres', CONFIG)
