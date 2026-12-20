"""Private account admin console. Run interactively; never pass secrets in args."""
import getpass
import json
import re
import urllib.error
import urllib.parse
import urllib.request


class NoRedirect(urllib.request.HTTPRedirectHandler):
    def redirect_request(self, *args, **kwargs):
        return None


def main():
    url = urllib.parse.urlsplit(input("Accounts Worker HTTPS URL: ").strip())
    if (url.scheme != "https" or not url.hostname or url.username
            or url.password or url.path not in ("", "/") or url.query or url.fragment):
        raise SystemExit("Invalid HTTPS origin")
    endpoint = f"https://{url.netloc}"
    secret = getpass.getpass("Accounts admin token (hidden): ").strip()
    if not re.fullmatch(r"[a-f0-9]{64}", secret):
        raise SystemExit("Invalid admin token")
    opener = urllib.request.build_opener(NoRedirect())

    def request(path, method="GET", data=None):
        headers = {"Authorization": f"Bearer {secret}"}
        payload = None
        if data is not None:
            payload = json.dumps(data).encode("utf-8")
            headers["Content-Type"] = "application/json"
        req = urllib.request.Request(endpoint + path, data=payload, headers=headers, method=method)
        try:
            with opener.open(req, timeout=20) as res:
                raw = res.read(1024 * 1024 + 1)
                if len(raw) > 1024 * 1024:
                    raise RuntimeError("Response too large")
                return json.loads(raw)
        except urllib.error.HTTPError as error:
            print(f"Request failed (HTTP {error.code})")
        except Exception:
            print("Connection failed")
        return None

    def account_id():
        value = input("Account ID: ").strip()
        if not re.fullmatch(r"[0-9a-f]{8}(?:-[0-9a-f]{4}){3}-[0-9a-f]{12}", value):
            print("Invalid account ID")
            return None
        return value

    while True:
        action = input("\n1. List accounts  2. Create account  3. New device invitation  4. Disable account  5. Approve registration  6. Set initial owner  0. Exit\n> ").strip()
        if action == "0":
            return
        if action == "1":
            result = request("/v1/admin/accounts")
            if result:
                for a in result["accounts"]:
                    print(a["id"], a["email"], "OWNER" if a.get("is_owner") else "", "disabled" if a["disabled_at"] else "pending" if a.get("pending_at") else "active")
        elif action == "2":
            email = input("Account email (identifier, not verified): ").strip()
            profile = input("First profile name: ").strip()
            result = request("/v1/admin/accounts", "POST", {"email": email, "profileName": profile})
            if result:
                print("Account ID:", result["accountId"])
                print("One-time invitation (expires in 24 h; deliver privately):", result["code"])
        elif action == "3":
            identifier = account_id()
            if identifier:
                result = request(f"/v1/admin/accounts/{identifier}/invites", "POST", {})
                if result:
                    print("One-time invitation (expires in 24 h; deliver privately):", result["code"])
        elif action == "5":
            identifier = account_id()
            if identifier and input("Approve this user after confirming their identity? Type APPROVE: ") == "APPROVE":
                if request(f"/v1/admin/accounts/{identifier}/approve", "POST", {}):
                    print("Account approved")
        elif action == "6":
            identifier = account_id()
            if identifier and input("Verify this is YOUR password-registered account. Type OWNER: ") == "OWNER":
                if request(f"/v1/admin/accounts/{identifier}/owner", "POST", {}):
                    print("Owner approved. Sign in with email/password in Marea to manage accounts.")
        elif action == "4":
            identifier = account_id()
            if identifier and input("Type DISABLE to revoke all account access: ") == "DISABLE":
                if request(f"/v1/admin/accounts/{identifier}/disable", "POST", {}):
                    print("Account disabled")


if __name__ == "__main__":
    main()
