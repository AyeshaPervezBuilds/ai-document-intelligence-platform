import getpass, json, urllib.request, urllib.parse, urllib.error

BASE = "http://localhost:8000"
EMAIL = "smartlivingvibes@gmail.com"


def call(method, path, data=None, token=None, form=False):
    headers, body = {}, None
    if token:
        headers["Authorization"] = "Bearer " + token
    if data is not None:
        if form:
            body = urllib.parse.urlencode(data).encode()
            headers["Content-Type"] = "application/x-www-form-urlencoded"
        else:
            body = json.dumps(data).encode()
            headers["Content-Type"] = "application/json"
    req = urllib.request.Request(BASE + path, data=body, headers=headers, method=method)
    try:
        with urllib.request.urlopen(req, timeout=30) as r:
            return r.status, r.read().decode()
    except urllib.error.HTTPError as e:
        return e.code, e.read().decode()
    except urllib.error.URLError:
        raise SystemExit("Backend band hai. Pehle uvicorn start karo.")


password = getpass.getpass("Password (type karte waqt nazar nahi aayega): ")
status, text = call("POST", "/auth/login", {"email": EMAIL, "password": password})
if status == 422:
    status, text = call("POST", "/auth/login", {"username": EMAIL, "password": password}, form=True)
print("login:", status)
if status != 200:
    raise SystemExit(text[:200])
token = json.loads(text)["access_token"]

status, text = call("GET", "/documents", token=token)
if status != 200:
    raise SystemExit("list fail: %s %s" % (status, text[:200]))
docs = json.loads(text)
if isinstance(docs, dict):
    docs = next((v for v in docs.values() if isinstance(v, list)), [])

to_delete = []
for d in docs:
    name = str(d.get("filename") or d.get("original_filename") or d.get("name"))
    keep = "final os" in name.lower().replace("_", " ")
    print("KEEP  " if keep else "DELETE", name, "[%s]" % d.get("status"))
    if not keep:
        to_delete.append((d["id"], name))

if not to_delete:
    raise SystemExit("Delete karne ko kuch nahi.")
if input("In %d files ko delete karun? (yes likho): " % len(to_delete)).strip().lower() != "yes":
    raise SystemExit("Kuch delete nahi hua.")
for doc_id, name in to_delete:
    status, _ = call("DELETE", "/documents/%s" % doc_id, token=token)
    print(name, "->", status)
