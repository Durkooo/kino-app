#!/bin/bash
# Pripraví testy v novom kontajneri: prekladač Swiftu 6.0 pre Linux (~2,5 GB) vedľa priečinka s testami.
# Použitie: skopíruj „testy“ do <pracovný priečinok>/tc a spusti odtiaľ ./priprava.sh
set -e
D=$(dirname $(readlink -f $0)); I=$D/../swiftimg; mkdir -p $I/root; cd $I
[ -x root/usr/bin/swiftc ] && { echo "prekladač už je"; exit 0; }
cat > pull.py <<'PY'
import json,subprocess
R="library/swift";T="6.0-noble"
def c(*a): return subprocess.run(["curl","-sS","-L",*a],capture_output=True,text=True).stdout
tok=json.loads(c(f"https://auth.docker.io/token?service=registry.docker.io&scope=repository:{R}:pull"))["token"]
A=["-H","Authorization: Bearer "+tok]
acc=sum((["-H","Accept: "+x] for x in ["application/vnd.oci.image.index.v1+json","application/vnd.docker.distribution.manifest.list.v2+json","application/vnd.oci.image.manifest.v1+json","application/vnd.docker.distribution.manifest.v2+json"]),[])
m=json.loads(c(*A,*acc,f"https://registry-1.docker.io/v2/{R}/manifests/{T}"))
if "manifests" in m:
    d=[x for x in m["manifests"] if x["platform"]["architecture"]=="amd64"][0]["digest"]
    m=json.loads(c(*A,*acc,f"https://registry-1.docker.io/v2/{R}/manifests/{d}"))
l=max(m["layers"],key=lambda x:x["size"])
subprocess.run(["curl","-sS","-L","-o","swift.tgz",*A,f"https://registry-1.docker.io/v2/{R}/blobs/{l['digest']}"],check=True)
PY
python3 -I pull.py; tar xzf swift.tgz -C root; rm swift.tgz; root/usr/bin/swiftc --version | head -1
