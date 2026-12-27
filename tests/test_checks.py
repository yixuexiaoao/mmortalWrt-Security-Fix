import io
import pathlib
import sys
import tarfile
import tempfile
import unittest

sys.path.insert(0, str(pathlib.Path(__file__).resolve().parents[1] / "scripts"))
from select_sdk import select
from verify_backports import edits
from verify_ipks import check, VERSION, ARCH

def archive(files):
    out=io.BytesIO()
    with tarfile.open(fileobj=out, mode="w:gz") as tf:
        for name, data in files.items():
            info=tarfile.TarInfo("./"+name)
            info.size=len(data)
            tf.addfile(info, io.BytesIO(data))
    return out.getvalue()

class Checks(unittest.TestCase):
    def test_sdk(self):
        name="immortalwrt-sdk-24.10.7-mediatek-filogic_gcc-13.3.0_musl.Linux-x86_64.tar.zst"
        line="a"*64+" *"+name
        self.assertEqual(select(line),("a"*64,name))
        with self.assertRaises(ValueError): select(line+"\n"+line)
        with self.assertRaises(ValueError): select(line.replace("24.10.7","25.12.2"))
        with self.assertRaises(ValueError): select(line.replace("x86_64","aarch64"))

    def test_backport_edits(self):
        a="diff --git a/test.c b/test.c\n--- a/test.c\n+++ b/test.c\n@@ -1,2 +1,2 @@\n context\n-old\n+new\n-- \n2.0\n"
        b=a.replace("context","different").replace("-1,2 +1,2","-25,2 +25,2")
        self.assertEqual(edits(a), edits(b))
        self.assertEqual(edits(a), edits(b.split("\n",1)[1]))
        self.assertNotEqual(edits(a),edits(b.replace("+new","+other")))
        with self.assertRaises(ValueError): edits(a.replace("+new\n",""))

    def test_ipk(self):
        pld=bytearray(64); pld[:6]=b"\x7fELF\x02\x01"; pld[18:20]=(183).to_bytes(2,"little")
        ctl=f"Package: uhttpd\nVersion: {VERSION}\nArchitecture: {ARCH}\n".encode()
        valid=archive({"debian-binary":b"2.0\n","control.tar.gz":archive({"control":ctl}),"data.tar.gz":archive({"usr/sbin/uhttpd":pld})})
        with tempfile.TemporaryDirectory() as td:
            p=pathlib.Path(td)/"test.ipk"; p.write_bytes(valid)
            check(p,"uhttpd","usr/sbin/uhttpd")
            with self.assertRaises(ValueError): check(p,"uhttpd-mod-ubus","usr/sbin/uhttpd")
            pld[18:20]=(62).to_bytes(2,"little")
            p.write_bytes(archive({"debian-binary":b"2.0\n","control.tar.gz":archive({"control":ctl}),"data.tar.gz":archive({"usr/sbin/uhttpd":pld})}))
            with self.assertRaises(ValueError): check(p,"uhttpd","usr/sbin/uhttpd")

if __name__ == "__main__":
    unittest.main()
