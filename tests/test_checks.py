import io
import pathlib
import sys
import subprocess
import os
import shutil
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

    def test_sdk_ax6(self):
        ax6="immortalwrt-sdk-24.10.7-qualcommax-ipq807x_gcc-13.3.0_musl.Linux-x86_64.tar.zst"
        ax6000=ax6.replace("qualcommax-ipq807x","mediatek-filogic")
        idx="a"*64+" *"+ax6+"\n"+"b"*64+" *"+ax6000
        self.assertEqual(select(idx,target="qualcommax/ipq807x"),("a"*64,ax6))
        self.assertEqual(select(idx,target="mediatek/filogic"),("b"*64,ax6000))
        with self.assertRaises(ValueError): select("b"*64+" *"+ax6000,target="qualcommax/ipq807x")
        with self.assertRaises(ValueError): select(idx,target="qualcommax/ipq60xx")

    def test_device_profile(self):
        root=pathlib.Path(__file__).resolve().parents[1]
        mocks = r"""
id() { echo 0; }
ubus() { echo '{}'; }
jsonfilter() {
  cat >/dev/null
  case "$2" in
    '@.board_name') echo "$MOCK_BOARD";;
    '@.release.distribution') echo ImmortalWrt;;
    '@.release.version') echo 24.10.7;;
    '@.release.revision') echo "$MOCK_REVISION";;
    '@.release.target') echo "$MOCK_TARGET";;
  esac
}
uname() { case "$1" in -r) echo 6.6.159;; -m) echo aarch64;; esac; }
opkg() { echo "uhttpd-mod-ubus - 2025.07.06~7e64e8ba-r5"; }
pidof() { :; }
wget() { :; }
sha256sum() { :; }
. "$HERE/common.sh"
check_router
"""
        profiles={
            "ax6000":("xiaomi,redmi-router-ax6000-ubootmod","mediatek/filogic"),
            "ax6":("redmi,ax6-stock","qualcommax/ipq807x"),
        }
        with tempfile.TemporaryDirectory() as td:
            shutil.copy(root/"router/common.sh",td)
            for profile,(board,target) in profiles.items():
                shutil.copy(root/"router/profiles"/(profile+".sh"), pathlib.Path(td)/"device-profile.sh")
                for other,(b,t) in profiles.items():
                    env=dict(os.environ,HERE=td,MOCK_BOARD=b,MOCK_TARGET=t,MOCK_REVISION="r34055-54f94ca5b1e3")
                    run=subprocess.run(["sh","-ec",mocks],env=env,capture_output=True,text=True)
                    self.assertEqual(run.returncode==0,other==profile,run.stdout+run.stderr)
                env=dict(os.environ,HERE=td,MOCK_BOARD=board,MOCK_TARGET=target,MOCK_REVISION="r-incorrect")
                self.assertNotEqual(subprocess.run(["sh","-ec",mocks],env=env,capture_output=True).returncode,0)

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
