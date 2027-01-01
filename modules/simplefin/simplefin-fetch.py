"""Pull transactions from SimpleFIN Bridge into per-account hledger journals.

Usage:
    simplefin-fetch accounts     list SimpleFIN account ids
    simplefin-fetch balances     current balance of every account, plus net worth
    simplefin-fetch              fetch since each journal's newest entry, minus `lookbackDays`
    simplefin-fetch 2027-01-01   fetch since a date (does not fetch before `startDate`)

The config is a json file at $SIMPLEFIN_CONFIG (generated from simplefin/default.nix)
    user          user the import must run as
    journalDir    each account appends to <journalDir>/<name>.journal
    rulesDir      each account is converted with <rulesDir>/<name>.csv.rules
    accountsFile  JSON file: {"<simplefin account id>": "<name>"}
    startDate     never import anything posted before this date
    lookbackDays  overlap re-fetched before each journal's newest entry

For every account, for each run:
  1. drops pending transactions (they're imported once they post)
  2. drops anything before startDate
  3. drops ids already in the journal (the rules file tags entries `sfin_id:`)
  4. writes the rest as CSV (id, date, amount, description, payee, transacted)
     - date == posted date; transacted == actual transaction date (falls back to `date` if bank doesnt provide it)
  5. converts it with hledger + the rules file
  6. checks every converted entry carries an `sfin_id:` tag
  7. appends the result to the journal (only if 5 and 6 succeeded)

Dates are in the machine's local timezone.
The exit status is non-zero if any account failed, or if SimpleFIN reported a
connection problem (e.g. the bank needs re-auth).
"""

import argparse
import base64
import csv
import fcntl
import json
import os
import pwd
import re
import subprocess
import sys
import tempfile
import urllib.error
import urllib.parse
import urllib.request
from datetime import date, datetime, timedelta
from decimal import Decimal
from pathlib import Path
from typing import Any, TypedDict

DESCRIPTION = (
    "Pull transactions from SimpleFIN Bridge into per-account hledger journals."
)

SFIN_ID = re.compile(r"sfin_id:([^\s,]+)")

# journal entries have their date at the beginning of the line
ENTRY_DATE = re.compile(r"^(\d{4}-\d{2}-\d{2})", re.MULTILINE)

# SimpleFIN's JSON objects (response, account, transaction) are used as-is
JSON = dict[str, Any]


class Config(TypedDict):
    user: str
    journalDir: str
    rulesDir: str
    accountsFile: str
    startDate: str
    lookbackDays: int


# --- config ---------------------------------------------------------------


def load_config() -> Config:
    with open(os.environ["SIMPLEFIN_CONFIG"]) as f:
        return json.load(f)


def load_accounts(path: str) -> dict[str, str]:
    """SimpleFIN account id -> name. Missing file means no accounts yet."""
    try:
        with open(path) as f:
            return json.load(f)
    except FileNotFoundError:
        return {}


def check_user(expected: str) -> None:
    """Running as anyone else either can't read the secret, or (as root)
    creates journals the scheduled run can't append to later."""
    current = pwd.getpwuid(os.geteuid()).pw_name
    if current != expected:
        sys.exit(
            f"simplefin-fetch must run as {expected}, not {current} "
            f"(e.g. sudo -u {expected} simplefin-fetch ...)"
        )


def to_timestamp(day: date) -> int:
    """Local midnight of `day`, as a unix timestamp."""
    return int(datetime(day.year, day.month, day.day).timestamp())


def journal_path(config: Config, name: str) -> Path:
    return Path(config["journalDir"]) / f"{name}.journal"


def lock_journals(journal_dir: Path) -> int:
    """Take an exclusive lock on the journal directory for the rest of the
    run, so a manual run and the timer can't both append the same
    transactions.

    Returns the fd, which must stay open.
    """
    journal_dir.mkdir(parents=True, exist_ok=True)
    fd = os.open(journal_dir, os.O_RDONLY)
    try:
        fcntl.flock(fd, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError:
        sys.exit("another simplefin-fetch run is in progress")
    return fd


# --- SimpleFIN API --------------------------------------------------------


def parse_access_url(access_url: str) -> tuple[str, str]:
    """Split the Access URL (https://user:pass@host/path) into a base URL without credentials and a Basic auth header value."""
    parts = urllib.parse.urlsplit(access_url)
    if not (parts.hostname and parts.username and parts.password):
        sys.exit(
            "SimpleFIN Access URL is malformed (expected https://user:pass@host/path)"
        )

    netloc = parts.hostname + (f":{parts.port}" if parts.port else "")
    base = urllib.parse.urlunsplit((parts.scheme, netloc, parts.path, "", ""))

    creds = (
        f"{urllib.parse.unquote(parts.username)}:{urllib.parse.unquote(parts.password)}"
    )
    auth = "Basic " + base64.b64encode(creds.encode()).decode()
    return base, auth


def read_access_url() -> str:
    """The Access URL from the systemd credential. Only readable by the unit."""
    creds = os.environ.get("CREDENTIALS_DIRECTORY")
    if not creds:
        sys.exit("no SimpleFIN credential; run `simplefin-fetch`, not the unwrapped script")
    return (Path(creds) / "access_url").read_text().strip()


def fetch_accounts(**params: str | int) -> JSON:
    """GET /accounts and return the parsed response."""
    base, auth = parse_access_url(read_access_url())
    url = f"{base.rstrip('/')}/accounts?{urllib.parse.urlencode(params)}"

    headers = {"Authorization": auth, "User-Agent": "simplefin-fetch"}
    request = urllib.request.Request(url, headers=headers)
    try:
        with urllib.request.urlopen(request, timeout=120) as resp:
            data: JSON = json.load(resp)
    except urllib.error.HTTPError as e:
        body = e.read().decode(errors="replace").strip()[:500]
        sys.exit(f"SimpleFIN request failed: HTTP {e.code} {e.reason}: {body}")
    except urllib.error.URLError as e:
        sys.exit(f"SimpleFIN request failed: {e.reason}")

    return data


def report_errors(data: JSON) -> bool:
    """SimpleFIN reports per-connection problems (e.g. the bank needs re-auth) inside a successful response,
    so surface them through stderr. Returns True if there were any."""
    messages = [str(msg) for msg in data.get("errors", [])]
    messages += [str(err.get("msg", err)) for err in data.get("errlist", [])]
    for msg in messages:
        print(f"SimpleFIN: {msg}", file=sys.stderr)
    return bool(messages)


# --- journal --------------------------------------------------------------


def seen_ids(journal: Path) -> set[str]:
    """SimpleFIN transaction ids already imported into this journal"""
    if not journal.exists():
        return set()
    return set(SFIN_ID.findall(journal.read_text()))


def latest_date(journal: Path) -> date | None:
    """Date of the newest entry in this journal, or None if it has none."""
    if not journal.exists():
        return None
    dates = ENTRY_DATE.findall(journal.read_text())
    return max((date.fromisoformat(d) for d in dates), default=None)


def new_transactions(account: JSON, seen: set[str], floor: int) -> list[JSON]:
    """Posted transactions at or after `floor` that are not in `seen`."""

    def wanted(t: JSON) -> bool:
        if t.get("pending", False):
            return False
        if t["posted"] < floor:
            return False
        return t["id"] not in seen

    return [t for t in account.get("transactions", []) if wanted(t)]


def write_csv(transactions: list[JSON], path: Path) -> None:
    with open(path, "w", newline="") as f:
        writer = csv.writer(f)
        for t in transactions:
            posted = datetime.fromtimestamp(t["posted"]).date()
            transacted = (
                datetime.fromtimestamp(t["transacted_at"]).date()
                if t.get("transacted_at")
                else posted
            )
            writer.writerow(
                [
                    t["id"],
                    posted.isoformat(),
                    t["amount"],
                    t.get("description", ""),
                    t.get("payee", ""),
                    transacted.isoformat(),
                ]
            )


def convert(csv_path: Path, rules: Path) -> str | None:
    """Run the CSV through hledger with the account's rules file.

    Returns journal text, or None if hledger failed.
    """
    result = subprocess.run(
        ["hledger", "-f", str(csv_path), "--rules", str(rules), "print"],
        capture_output=True,
        text=True,
    )
    if result.returncode != 0:
        print(result.stderr, file=sys.stderr, end="")
        return None
    return result.stdout


def untagged_entries(text: str) -> int:
    """How many converted entries lack an `sfin_id:` tag. Without the tag the
    entry would be imported again on every run."""
    return len(ENTRY_DATE.findall(text)) - len(SFIN_ID.findall(text))


def append(journal: Path, text: str) -> None:
    journal.parent.mkdir(parents=True, exist_ok=True)
    with open(journal, "a") as f:
        f.write("\n" + text)


# --- commands -------------------------------------------------------------


def import_account(
    config: Config, account: JSON, name: str, floor: int, tmpdir: str
) -> bool:
    """Import one account. Returns False if it failed."""
    rules = Path(config["rulesDir"]) / f"{name}.csv.rules"
    journal = journal_path(config, name)

    if not rules.exists():
        print(f"{name}: missing rules file {rules}, skipping", file=sys.stderr)
        return False

    transactions = new_transactions(account, seen_ids(journal), floor)
    if not transactions:
        print(f"{name}: nothing new")
        return True

    csv_path = Path(tmpdir) / f"{name}.csv"
    write_csv(transactions, csv_path)

    text = convert(csv_path, rules)
    if text is None:
        print(f"{name}: hledger failed to convert, nothing appended", file=sys.stderr)
        return False

    entries = len(ENTRY_DATE.findall(text))
    if entries == 0:
        # the rules file skipped every row
        print(f"{name}: nothing new")
        return True

    missing = untagged_entries(text)
    if missing > 0:
        print(
            f"{name}: {missing} converted entr{'y' if missing == 1 else 'ies'} lack an sfin_id: tag, "
            f"nothing appended (add `comment sfin_id:%id` to {rules})",
            file=sys.stderr,
        )
        return False

    append(journal, text)
    print(f"{name}: {entries} new transaction(s)")
    return True


def fetch_start(config: Config, accounts: dict[str, str], since: str | None) -> int:
    """Timestamp to fetch from.

    Without `since`, starts `lookbackDays` before the oldest of the journals'
    newest entries.

    An account with an empty journal fetches everything since startDate.
    """
    floor = date.fromisoformat(config["startDate"])
    if since:
        return to_timestamp(max(date.fromisoformat(since), floor))

    lookback = timedelta(days=config["lookbackDays"])
    starts: list[date] = []
    for name in accounts.values():
        latest = latest_date(journal_path(config, name))
        if latest is None:
            return to_timestamp(floor)
        starts.append(latest - lookback)

    return to_timestamp(max(min(starts), floor))


def cmd_accounts(config: Config) -> int:
    data = fetch_accounts(**{"balances-only": 1})
    had_errors = report_errors(data)
    for a in data.get("accounts", []):
        org = a.get("org", {})
        print(
            a["id"],
            org.get("name") or org.get("domain") or "?",
            a.get("name", ""),
            sep="\t",
        )
    return 1 if had_errors else 0


def format_money(amount: Decimal, currency: str) -> str:
    """$-1234.5 -> -$1,234.50; other currencies get their code as a suffix."""
    sign = "-" if amount < 0 else ""
    if currency == "USD":
        return f"{sign}${abs(amount):,.2f}"
    return f"{sign}{abs(amount):,.2f} {currency}"


def cmd_balances(config: Config) -> int:
    """Print every account's current balance and the total per currency.

    Credit cards and loans come back from SimpleFIN as negative balances,
    so the total is net worth across linked accounts.
    """
    names = load_accounts(config["accountsFile"])
    data = fetch_accounts(**{"balances-only": 1})
    had_errors = report_errors(data)

    rows: list[tuple[str, str, str]] = []
    totals: dict[str, Decimal] = {}
    for a in data.get("accounts", []):
        org = a.get("org", {})
        name = names.get(a["id"]) or f"{org.get('name') or org.get('domain') or '?'} {a.get('name', '')}"
        currency = a.get("currency", "USD")
        balance = Decimal(a["balance"])
        as_of = datetime.fromtimestamp(a["balance-date"]).strftime("%Y-%m-%d %H:%M")

        totals[currency] = totals.get(currency, Decimal(0)) + balance
        rows.append((name, format_money(balance, currency), f"as of {as_of}"))

    for currency, total in sorted(totals.items()):
        rows.append(("net worth", format_money(total, currency), ""))

    name_w = max((len(r[0]) for r in rows), default=0)
    amount_w = max((len(r[1]) for r in rows), default=0)
    account_rows = len(rows) - len(totals)
    for i, (name, amount, as_of) in enumerate(rows):
        if i == account_rows:
            print("─" * (name_w + 2 + amount_w))
        print(f"{name:<{name_w}}  {amount:>{amount_w}}  {as_of}".rstrip())

    return 1 if had_errors else 0


def cmd_fetch(config: Config, since: str | None) -> int:
    accounts = load_accounts(config["accountsFile"])
    if not accounts:
        print(
            f"no accounts in {config['accountsFile']}; run 'simplefin-fetch accounts' "
            'and add {"<id>": "<name>"} entries',
            file=sys.stderr,
        )
        return 0

    lock_journals(Path(config["journalDir"]))

    floor = to_timestamp(date.fromisoformat(config["startDate"]))
    start = fetch_start(config, accounts, since)

    data = fetch_accounts(**{"start-date": start})
    # still import whatever came back, but fail the run so it gets noticed
    ok = not report_errors(data)
    by_id = {a["id"]: a for a in data.get("accounts", [])}

    with tempfile.TemporaryDirectory() as tmpdir:
        for account_id, name in accounts.items():
            account = by_id.get(account_id)
            if account is None:
                print(
                    f"{name}: account {account_id} not in SimpleFIN response",
                    file=sys.stderr,
                )
                ok = False
                continue
            ok &= import_account(config, account, name, floor, tmpdir)

    return 0 if ok else 1


def main() -> int:
    parser = argparse.ArgumentParser(prog="simplefin-fetch", description=DESCRIPTION)
    parser.add_argument(
        "arg",
        nargs="?",
        help="'accounts', 'balances', or a YYYY-MM-DD date to fetch since",
    )
    args = parser.parse_args()

    config = load_config()
    check_user(config["user"])
    if args.arg == "accounts":
        return cmd_accounts(config)
    if args.arg == "balances":
        return cmd_balances(config)
    return cmd_fetch(config, args.arg)


if __name__ == "__main__":
    sys.exit(main())
