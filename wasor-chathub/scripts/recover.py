import base64
import hashlib
import json
import sys
from pathlib import Path

from cryptography.hazmat.primitives.ciphers.aead import AESGCM

if len(sys.argv) != 3:
    raise SystemExit('python recover.py export.json PRIVATE_DIRECTORY')
private = Path(sys.argv[2])
rows = json.loads(Path(sys.argv[1]).read_text(encoding='utf-8-sig'))
if isinstance(rows, dict):
    rows = rows['result']
if rows and 'results' in rows[0]:
    rows = rows[0]['results']
rows.sort(key=lambda r: r['part'])
if [r['part'] for r in rows] != list(range(len(rows))):
    raise ValueError('Missing or duplicate chunks')
data = b''.join(base64.b64decode(r['payload'], validate=True) for r in rows)
digest = json.loads((private / 'migration.json').read_text())['digest']
key = (private / 'archive.key').read_bytes()
original = AESGCM(key).decrypt(data[:12], data[12:], digest.encode())
if hashlib.sha256(original).hexdigest() != digest:
    raise ValueError('Wrong snapshot')
with (private / 'recovered-public.zip').open('xb') as output:
    output.write(original)
