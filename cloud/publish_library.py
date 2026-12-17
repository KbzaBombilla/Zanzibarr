#!/usr/bin/env python3
"""Publish a private catalog of own/authorized NZB files.
Dry run by default. AWS credentials are read from environment/profile.
The catalog is committed last. No remote object is deleted.
"""
import argparse
import hashlib
import json
import os
from pathlib import Path
import xml.etree.ElementTree as ET

MAX_FILE = 32 * 1024 * 1024
MAX_CATALOG = 16 * 1024 * 1024
VIDEO = {".mkv", ".mp4", ".avi", ".m4v", ".mov", ".ts", ".m2ts", ".wmv", ".webm"}

def digest(data):
    return hashlib.sha256(data).hexdigest()

def read_limited(path):
    if path.stat().st_size > MAX_FILE:
        raise ValueError(f"Object exceeds 32 MiB: {path.name}")
    with path.open("rb") as f:
        data = f.read(MAX_FILE + 1)
    if not data or len(data) > MAX_FILE:
        raise ValueError(f"Invalid object size: {path.name}")
    return data

def release_name(path, root, manifest):
    if manifest:
        value = json.loads(manifest)
        files = value.get("files", [])
        candidates = []
        for f in files:
            if not isinstance(f, dict):
                continue
            name = f.get("original_name") or f.get("publish_name") or f.get("path")
            if not isinstance(name, str) or not name.strip():
                continue
            name = name.replace("\\", "/").split("/")[-1].strip()
            size = f.get("size", 0)
            size = size if isinstance(size, (int, float)) else 0
            candidates.append((Path(name).suffix.lower() in VIDEO, size, name))
        if candidates:
            return max(candidates)[2]
    for node in root.iter():
        if node.tag.rsplit("}", 1)[-1] == "meta" and node.get("type", "").lower() in {"title", "name"}:
            if node.text and node.text.strip():
                return node.text.strip()
    return path.stem

def inventory(folder):
    for path in sorted(folder.rglob("*")):
        if path.is_symlink() or not path.is_file() or path.suffix.lower() != ".nzb":
            continue
        data = read_limited(path)
        root = ET.fromstring(data)
        if root.tag.rsplit("}", 1)[-1].lower() != "nzb":
            raise ValueError(f"Invalid NZB XML: {path.name}")
        side = path.with_suffix(".manifest.json")
        manifest = read_limited(side) if side.is_file() and not side.is_symlink() else None
        name = release_name(path, root, manifest)
        if not name or len(name) > 2048:
            raise ValueError(f"Invalid release name: {path.name}")
        nzb_hash = digest(data)
        manifest_hash = digest(manifest) if manifest else None
        ident = digest(f"{nzb_hash}:{manifest_hash or ''}".encode())
        entry = {"id": ident, "releaseName": name, "nzb": nzb_hash, "manifest": manifest_hash}
        yield entry, data, manifest

def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("folder", type=Path)
    parser.add_argument("--bucket", default="marea-library")
    parser.add_argument("--endpoint", default=os.environ.get("AWS_ENDPOINT_URL", ""))
    parser.add_argument("--publish", action="store_true")
    parser.add_argument("--allow-empty", action="store_true")
    args = parser.parse_args()
    if not args.folder.is_dir():
        parser.error("Folder does not exist")
    client = None
    if args.publish:
        from urllib.parse import urlparse
        endpoint = urlparse(args.endpoint)
        if endpoint.scheme != "https" or not endpoint.hostname or not endpoint.hostname.endswith(".r2.cloudflarestorage.com") or endpoint.username or endpoint.query:
            parser.error("Use your HTTPS R2 S3 API endpoint")
        import boto3
        from botocore.config import Config
        client = boto3.client("s3", endpoint_url=args.endpoint, region_name="auto",
                              config=Config(signature_version="s3v4"))
    entries = {}
    seen = set()
    uploaded = 0
    def put_if_missing(key, data, mime):
        nonlocal uploaded
        if key in seen:
            return
        seen.add(key)
        if not client:
            return
        from botocore.exceptions import ClientError
        try:
            existing = client.head_object(Bucket=args.bucket, Key=key)
            if existing["ContentLength"] != len(data):
                raise ValueError("Existing immutable object has unexpected size")
        except ClientError as error:
            if str(error.response["Error"]["Code"]) not in {"404", "NoSuchKey", "NotFound"}:
                raise
            client.put_object(Bucket=args.bucket, Key=key, Body=data, ContentType=mime)
            uploaded += 1
    for entry, nzb, manifest in inventory(args.folder):
        entries.setdefault(entry["id"], entry)
        if len(entries) > 50000:
            raise ValueError("Catalog exceeds 50,000 entries")
        put_if_missing("objects/" + entry["nzb"] + ".nzb", nzb, "application/xml")
        if manifest:
            put_if_missing("objects/" + entry["manifest"] + ".manifest.json", manifest, "application/json")
    if not entries and not args.allow_empty:
        parser.error("Empty catalog: use --allow-empty only if intentional")
    payload = json.dumps({"version": 1, "entries": sorted(entries.values(), key=lambda e: e["id"])},
                         ensure_ascii=False, separators=(",", ":")).encode()
    if len(payload) > MAX_CATALOG:
        raise ValueError("Catalog exceeds 16 MiB")
    if client:
        client.put_object(Bucket=args.bucket, Key="catalog.json", Body=payload, ContentType="application/json")
    print(f"{'Published' if client else 'Dry run'}: {len(entries)} entries, {len(payload)} catalog bytes, {uploaded} new objects.")
    print("Remote objects are never deleted automatically.")

if __name__ == "__main__":
    main()
