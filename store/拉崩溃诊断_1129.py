# -*- coding: utf-8 -*-
"""拉 NotaryTrack build 76/78 的 ASC 崩溃诊断（diagnosticSignatures——苹果崩溃报告官方API）
健哥 2026-11-29 报：加客户保存后点签署单页必崩（两次复现）。
"""
import time, json, base64, sys, urllib.request

sys.stdout.reconfigure(encoding="utf-8", errors="replace")

KEY_ID = "L3UHT69Y77"
ISSUER_ID = "98812827-46d0-4c8f-9b91-35d4f783e6df"
P8_PATH = r"E:\AI-Projects\个人成长\50-Skills\密钥\苹果\AuthKey_L3UHT69Y77.p8"
APP_ID = "6832398956"

from cryptography.hazmat.primitives.serialization import load_pem_private_key
from cryptography.hazmat.primitives.asymmetric import ec
from cryptography.hazmat.primitives import hashes

key = load_pem_private_key(open(P8_PATH, "rb").read(), password=None)
def b64(d): return base64.urlsafe_b64encode(d).rstrip(b"=").decode()
h = b64(json.dumps({"alg": "ES256", "kid": KEY_ID, "typ": "JWT"}).encode())
p = b64(json.dumps({"iss": ISSUER_ID, "iat": int(time.time()), "exp": int(time.time()) + 1200, "aud": "appstoreconnect-v1"}).encode())
sig = key.sign(f"{h}.{p}".encode(), ec.ECDSA(hashes.SHA256()))
def raw(s):
    i = 2
    if s[1] & 0x80: i += s[1] & 0x7f
    def ri():
        nonlocal i
        i += 1; ln = s[i]; i += 1
        if ln & 0x80:
            n = ln & 0x7f; ln = 0
            for _ in range(n): ln = (ln << 8) | s[i]; i += 1
        v = int.from_bytes(s[i:i+ln], "big"); i += ln; return v.to_bytes(32, "big")
    return ri() + ri()
jwt = f"{h}.{p}.{b64(raw(sig))}"

def asc(url):
    req = urllib.request.Request(url, headers={"Authorization": "Bearer " + jwt})
    try:
        with urllib.request.urlopen(req, timeout=60) as r:
            return json.loads(r.read() or b"{}")
    except urllib.error.HTTPError as e:
        body = e.read().decode(errors="replace")
        print(f"HTTP {e.code}: {body[:600]}", flush=True)
        return {}

# 1. 找今天上传的 builds（76/78）
r = asc(f"https://api.appstoreconnect.apple.com/v1/builds?filter[app]={APP_ID}&sort=-uploadedDate&limit=4")
for b in r.get("data", []):
    bid = b["id"]
    ver = b["attributes"]["version"]
    print(f"\n=== build {ver} ({bid[:8]}…) ===", flush=True)
    # 2. 崩溃诊断签名
    r2 = asc(f"https://api.appstoreconnect.apple.com/v1/builds/{bid}/diagnosticSignatures")
    sigs = r2.get("data", [])
    if not sigs:
        print("  无诊断签名（可能还没上报/没崩溃）", flush=True)
        continue
    for s in sigs:
        print(f"  signature: {s['attributes'].get('signature','?')}  weight={s['attributes'].get('weight','?')}", flush=True)
