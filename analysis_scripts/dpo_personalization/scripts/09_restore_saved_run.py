## Anna Mokhova
from pathlib import Path
import shutil
import hashlib

source = Path('src/saved_run/output')
output = Path('output')


def digest(path):
    h = hashlib.sha256()
    with path.open('rb') as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b''):
            h.update(chunk)
    return h.digest()


def main():
    files = sorted(p for p in source.rglob('*') if p.is_file())
    if not files:
        raise FileNotFoundError(source)
    for p in files:
        target = output / p.relative_to(source)
        if target.exists() and digest(p) != digest(target):
            raise FileExistsError(f'Existing file differs: {target}')
    for p in files:
        target = output / p.relative_to(source)
        if not target.exists():
            target.parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(p, target)
    print(f'Restored {len(files)} archived files to {output}')


if __name__ == '__main__':
    main()
