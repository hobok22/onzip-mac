
import hashlib
import os
import re

import stat
import tempfile
import unicodedata
import zipfile
from pathlib import Path

DEFAULT_OUT = Path.home() / "Desktop" / "압축파일 호환용"
UTF8_FLAG = 0x800
RESERVED = {"CON", "PRN", "AUX", "NUL",
            *(f"COM{i}" for i in range(1, 10)),
            *(f"LPT{i}" for i in range(1, 10)),
            "COM¹", "COM²", "COM³", "LPT¹", "LPT²", "LPT³"}
INVALID = re.compile(r'[<>:"\\|?*\x00-\x1f]')


def normalized_name(info):
    name = info.filename
    if not (info.flag_bits & UTF8_FLAG):
        # zipfile은 UTF-8 플래그가 없는 파일명을 CP437로 읽는다.
        # macOS가 저장한 원시 UTF-8 바이트를 복원한다.
        name = name.encode("cp437").decode("utf-8")
    return unicodedata.normalize("NFC", name)


def excluded(name):
    return any(p in {"__MACOSX", ".DS_Store"} or p.startswith("._")
               for p in name.split("/"))


def validate_name(name):
    parts = name.removesuffix("/").split("/")
    if not name or name.startswith("/") or any(
        not p or p in {".", ".."} or INVALID.search(p)
        or p.endswith((" ", "."))
        or p.split(".")[0].rstrip(" ").upper() in RESERVED
        or len(p.encode("utf-16-le")) // 2 > 255
        for p in parts
    ):
        raise ValueError(f"Windows에서 안전하지 않은 경로: {name!r}")
    return parts


def digest_stream(stream):
    h = hashlib.sha256()
    while True:
        chunk = stream.read(1024 * 1024)
        if not chunk:
            return h.hexdigest()
        h.update(chunk)


def copy_and_digest(source, target):
    h = hashlib.sha256()
    while True:
        chunk = source.read(1024 * 1024)
        if not chunk:
            return h.hexdigest()
        h.update(chunk)
        target.write(chunk)


def convert(src, outdir):
    src = src.expanduser().resolve(strict=True)
    outdir = outdir.expanduser()
    if not outdir.is_dir(): raise ValueError("저장 폴더를 다시 선택하세요.")
    stem = unicodedata.normalize("NFC",src.stem)[:75].rstrip(" .") or "Design"
    stem = re.sub(r"(?i)(?:_winzip|_win|-windows|[.]zip)+$", "", stem) or "Design"
    if INVALID.search(stem): stem="Design"
    expected = {}
    nodes = {}
    fd, temp_name = tempfile.mkstemp(prefix=".zip-convert-", suffix=".tmp", dir=outdir)
    os.close(fd)
    temp = Path(temp_name)
    try:
        with zipfile.ZipFile(src, "r") as original, zipfile.ZipFile(
            temp, "w", compression=zipfile.ZIP_DEFLATED, compresslevel=6
        ) as result:
            for info in original.infolist():
                name = normalized_name(info)
                if excluded(name):
                    continue
                if "\x00" in info.orig_filename or info.flag_bits & 1:
                    raise ValueError(f"지원하지 않는 ZIP 항목: {name!r}")
                mode = (info.external_attr >> 16) & 0o170000
                if mode not in (0, stat.S_IFREG, stat.S_IFDIR):
                    raise ValueError(f"일반 파일이 아닌 ZIP 항목: {name!r}")
                if info.is_dir() and info.file_size: raise ValueError("잘못된 디렉터리")
                parts = validate_name(name)
                # Windows의 대소문자 구분 없는 경로 충돌 검출.
                for depth in range(1, len(parts) + 1):
                    path = "/".join(parts[:depth])
                    key = path.casefold()
                    is_dir = depth < len(parts) or info.is_dir()
                    value = (path, is_dir)
                    if key in nodes and nodes[key] != value:
                        raise ValueError(f"Windows 경로 충돌: {path}")
                    nodes[key] = value
                if name in expected:
                    raise ValueError(f"중복 경로: {name}")
                item = zipfile.ZipInfo(name, info.date_time)
                item.create_system = 0
                item.external_attr = 0x10 if info.is_dir() else 0x20
                item.compress_type = (
                    zipfile.ZIP_STORED if info.is_dir() else zipfile.ZIP_DEFLATED
                )
                if info.is_dir():
                    result.writestr(item, b"")
                    expected[name] = hashlib.sha256(b"").hexdigest()
                else:
                    item.file_size = info.file_size
                    with original.open(info) as source, result.open(item, "w") as target:
                        expected[name] = copy_and_digest(source, target)

            # 필터링된 항목까지 포함하여 원본 ZIP 무결성을 검사한다.
            bad = original.testzip()
            if bad is not None:
                raise ValueError(f"원본 CRC 오류: {bad}")
        if not any(not name.endswith("/") for name in expected):
            raise ValueError("변환할 일반 파일이 없습니다.")

        with zipfile.ZipFile(temp) as check:
            if check.testzip() is not None:
                raise ValueError("변환본 CRC 검사 실패")
            actual = {}
            for entry in check.infolist():
                name = entry.filename
                if excluded(name) or not unicodedata.is_normalized("NFC", name):
                    raise ValueError(f"파일명 정상화 실패: {name}")
                if not name.isascii() and not (entry.flag_bits & UTF8_FLAG):
                    raise ValueError(f"UTF-8 플래그 누락: {name}")
                if entry.compress_type not in (zipfile.ZIP_STORED, zipfile.ZIP_DEFLATED):
                    raise ValueError(f"예상하지 못한 압축 방식: {name}")
                with check.open(entry) as f:
                    actual[name] = digest_stream(f)
            if actual != expected or len(check.infolist()) != len(expected):
                raise ValueError("파일 개수 또는 SHA-256 비교 실패")

        # 검증이 끝난 파일만 공개하고, 기존 결과를 덮어쓰지 않는다.
        for index in range(1, 10000):
            suffix = "" if index == 1 else f"-{index}"
            dest = outdir / f"{stem}_WIN{suffix}.zip"
            try:
                os.link(temp, dest)
                break
            except FileExistsError:
                continue
        else:
            raise FileExistsError("사용할 수 있는 결과 파일명이 없습니다.")
        print(dest.absolute(),end=chr(0))
        return dest
    finally:
        temp.unlink(missing_ok=True)


import sys

def pack(z,p,name):
    if p.is_symlink() or not (p.is_file() or p.is_dir()):
        raise ValueError(f"링크 또는 특수 파일: {p}")
    if excluded(name): return
    z.write(p,name)
    if p.is_dir():
        for child in p.iterdir():
            pack(z,child,name+'/'+child.name)

def main(paths,out):
    raw=[]
    errors=[]
    for p in paths:
        try:
            if p.is_symlink(): raise ValueError("링크는 지원하지 않습니다")
            if p.is_file() and p.suffix.lower()=='.zip':
                convert(p,out)
            else:
                raw.append(p)
        except Exception as e: errors.append(f"{p.name} — {e}")
    if raw:
        try:
            if any(p.is_dir() and (out.resolve()==p.resolve() or p.resolve() in out.resolve().parents) for p in raw):
                raise ValueError("결과 폴더를 포함하지 않는 작업 폴더를 선택하세요.")
            with tempfile.TemporaryDirectory() as d:
                tmp=Path(d)/((raw[0].stem if len(raw)==1 else "Design")[:150]+'.zip')
                with zipfile.ZipFile(tmp,'w',strict_timestamps=False) as z:
                    for p in raw: pack(z,p,p.name)
                convert(tmp,out)
        except Exception as e: errors.append(str(e))
    if errors: sys.exit("변환 실패\n"+"\n".join(errors))

if __name__=="__main__": main(list(map(Path,sys.argv[2:])),Path(sys.argv[1]))
