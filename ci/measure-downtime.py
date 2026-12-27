"""Probe the public Nginx endpoint at a fixed rate during a deployment."""
import argparse
import concurrent.futures
import csv
import datetime as dt
import http.client
import json
from pathlib import Path
import socket
import time
from urllib.parse import urlsplit


def probe(url, timeout, origin):
    started = time.monotonic()
    stamp = dt.datetime.now(dt.timezone.utc).isoformat(timespec="milliseconds")
    status = 0
    version = ""
    result = "connection_error"
    parts = urlsplit(url)
    connection = http.client.HTTPConnection(parts.hostname, parts.port, timeout=timeout)
    try:
        connection.request("GET", parts.path or "/")
        response = connection.getresponse()
        status = response.status
        body = response.read()
        result = "success" if status == 200 else "http_error"
        if status == 200:
            try:
                version = json.loads(body).get("version", "")
            except (ValueError, AttributeError):
                pass
    except (TimeoutError, socket.timeout):
        result = "timeout"
    except (OSError, http.client.HTTPException):
        result = "connection_error"
    finally:
        connection.close()
    return {
        "timestamp_utc": stamp,
        "elapsed_seconds": round(started - origin, 6),
        "status": status,
        "result": result,
        "duration_ms": round((time.monotonic() - started) * 1000, 3),
        "version": version,
    }


def summarize(rows, rate, timeout):
    ordered = sorted(rows, key=lambda row: row["elapsed_seconds"])
    failures = sum(row["result"] != "success" for row in ordered)
    intervals = []
    first_failed = None
    for row in ordered:
        if row["result"] != "success":
            if first_failed is None:
                first_failed = row
        elif first_failed is not None:
            intervals.append({
                "first_failure_utc": first_failed["timestamp_utc"],
                "first_success_utc": row["timestamp_utc"],
                "estimated_seconds": round(row["elapsed_seconds"] - first_failed["elapsed_seconds"], 3),
            })
            first_failed = None
    if first_failed is not None:
        intervals.append({
            "first_failure_utc": first_failed["timestamp_utc"],
            "first_success_utc": None,
            "estimated_seconds": None,
        })
    return {
        "rate_requests_per_second": rate,
        "response_timeout_seconds": timeout,
        "sample_interval_seconds": 1 / rate,
        "total_requests": len(ordered),
        "failed_requests": failures,
        "failure_percent": round(100 * failures / len(ordered), 3) if ordered else None,
        "estimated_closed_downtime_seconds": round(sum(item["estimated_seconds"] or 0 for item in intervals), 3),
        "open_failure_interval": first_failed is not None,
        "failure_intervals": intervals,
    }


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--url", required=True)
    parser.add_argument("--rate", type=float, default=2)
    parser.add_argument("--timeout", type=float, default=1)
    parser.add_argument("--stop-file", type=Path, required=True)
    parser.add_argument("--requests", type=Path, required=True)
    parser.add_argument("--summary", type=Path, required=True)
    args = parser.parse_args()
    if not (0 < args.rate < 10 and args.timeout > 0):
        parser.error("Use a positive rate below the Nginx 10 r/s limit and a positive timeout.")

    origin = time.monotonic()
    interval = 1 / args.rate
    next_due = origin
    futures = []
    with concurrent.futures.ThreadPoolExecutor(max_workers=max(4, int(args.rate * args.timeout) + 2)) as pool:
        while not args.stop_file.exists():
            now = time.monotonic()
            if now >= next_due:
                futures.append(pool.submit(probe, args.url, args.timeout, origin))
                next_due += interval
                if next_due <= now:
                    next_due = now + interval  # do not send a burst after a scheduling delay
            else:
                time.sleep(min(0.05, next_due - now))
        rows = [future.result() for future in futures]

    rows.sort(key=lambda row: row["elapsed_seconds"])
    with args.requests.open("w", newline="", encoding="utf-8") as file:
        writer = csv.DictWriter(file, fieldnames=[
            "timestamp_utc", "elapsed_seconds", "status", "result", "duration_ms", "version"
        ])
        writer.writeheader()
        writer.writerows(rows)

    summary = summarize(rows, args.rate, args.timeout)
    args.summary.write_text(json.dumps(summary, indent=2) + "\n", encoding="utf-8")
    print(json.dumps(summary, indent=2))
    if not rows:
        raise SystemExit("No requests were recorded")


if __name__ == "__main__":
    main()
