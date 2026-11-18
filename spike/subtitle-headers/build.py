#!/usr/bin/env python3
"""Zips the spike channel into out/spike.zip with the server address filled in: SPIKE_BASE=http://<host>:<port> python3 build.py
The address stays out of the repository (it is only in the zip)."""
import os, sys, zipfile, re
base = os.environ.get("SPIKE_BASE", "")
if not re.fullmatch(r"http://[A-Za-z0-9.\-]+:[0-9]{2,5}", base):
    sys.exit("set SPIKE_BASE to http://host:port")
here = os.path.dirname(os.path.abspath(__file__))
chan = os.path.join(here, "channel")
os.makedirs(os.path.join(here, "out"), exist_ok=True)
out = os.path.join(here, "out", "spike.zip")
with zipfile.ZipFile(out, "w", zipfile.ZIP_DEFLATED) as z:
    for root, _, files in os.walk(chan):
        for f in files:
            p = os.path.join(root, f)
            data = open(p, "rb").read()
            if f == "SpikeScene.brs":
                data = data.replace(b"__SPIKE_BASE__", base.encode())
            z.writestr(os.path.relpath(p, chan), data)
print("wrote", out)
