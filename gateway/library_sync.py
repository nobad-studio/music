"""Authenticated, content-addressed storage for a paired personal library."""

import hashlib
import json
import os
import re
import tempfile

from flask import abort, jsonify, request, send_file

MAX_AUDIO_BYTES = 128 * 1024 * 1024
MAX_LYRICS = 64 * 1024
AUDIO_FORMATS = {"aac", "flac", "m4a", "mp3", "ogg", "opus", "wav"}
SHA256 = re.compile(r"[0-9a-f]{64}\Z")


def valid_text(value, limit):
    return isinstance(value, str) and 0 < len(value) <= limit and "\x00" not in value


def register_library_routes(app, db, root):
    def blob_path(digest):
        if not SHA256.fullmatch(digest):
            abort(404)
        return root() / "library-audio" / digest[:2] / digest

    @app.route("/library/blob/<digest>", methods=["GET", "PUT"])
    def library_blob(digest):
        path = blob_path(digest)
        if request.method in ("GET", "HEAD"):
            if not path.is_file():
                abort(404)
            return send_file(path, mimetype="application/octet-stream", conditional=True)

        size = request.content_length
        if size is None or not 0 < size <= MAX_AUDIO_BYTES:
            abort(413)
        request.max_content_length = MAX_AUDIO_BYTES
        if path.is_file():
            if path.stat().st_size != size:
                abort(409)
            return "", 204
        path.parent.mkdir(parents=True, exist_ok=True)
        checksum = hashlib.sha256()
        with tempfile.NamedTemporaryFile(dir=path.parent, delete=False) as staged:
            temporary = staged.name
            try:
                for chunk in iter(lambda: request.stream.read(256 * 1024), b""):
                    staged.write(chunk)
                    checksum.update(chunk)
                if staged.tell() != size or checksum.hexdigest() != digest:
                    abort(422)
                staged.close()
                os.replace(temporary, path)
            finally:
                staged.close()
                if os.path.exists(temporary):
                    os.unlink(temporary)
        return "", 201

    def validate(entity):
        if not isinstance(entity, dict) or not all(
            valid_text(entity.get(field), 256) for field in ("artist", "title")
        ):
            abort(400)
        edited = entity.get("edited")
        revision = entity.get("revision")
        if type(edited) is not int or not 0 <= edited <= 253402300799999:
            abort(400)
        if not isinstance(revision, str) or not SHA256.fullmatch(revision):
            abort(400)
        kind = entity.get("kind")
        common = {"kind", "artist", "title", "edited", "revision"}
        if kind == "audio":
            if set(entity) != common | {"sha256", "format", "name", "size"}:
                abort(400)
            digest = entity["sha256"]
            if not isinstance(digest, str) or not SHA256.fullmatch(digest):
                abort(400)
            fmt = entity["format"]
            if not isinstance(fmt, str) or fmt not in AUDIO_FORMATS:
                abort(400)
            name, size = entity["name"], entity["size"]
            if not valid_text(name, 255) or any(c in name for c in '/\\\r\n'):
                abort(400)
            if type(size) is not int or not 0 < size <= MAX_AUDIO_BYTES:
                abort(400)
            path = blob_path(digest)
            if not path.is_file() or path.stat().st_size != size:
                abort(409)
            return "audio:" + digest
        if kind == "lyrics":
            if set(entity) != common | {"key", "text", "offset", "source"}:
                abort(400)
            if not valid_text(entity["key"], 600) or not valid_text(entity["source"], 128):
                abort(400)
            if entity["text"] is not None and not valid_text(entity["text"], MAX_LYRICS):
                abort(400)
            if type(entity["offset"]) is not int or abs(entity["offset"]) > 600_000:
                abort(400)
            return "lyrics:" + entity["key"]
        abort(400)

    @app.post("/library/sync")
    def library_sync():
        body = request.json
        changes, after = body.get("changes", []), body.get("after", 0)
        if type(after) is not int or after < 0 or not isinstance(changes, list) or len(changes) > 16:
            abort(400)
        with db() as con:
            for change in changes:
                entity = validate(change)
                latest = con.execute(
                    "SELECT edited,revision FROM library_replica WHERE entity=?", (entity,)
                ).fetchone()
                if latest is None or (change["edited"], change["revision"]) > tuple(latest):
                    con.execute(
                        "INSERT OR REPLACE INTO library_replica(entity,edited,revision,body) "
                        "VALUES(?,?,?,?)",
                        (entity, change["edited"], change["revision"], json.dumps(change)),
                    )
            rows = con.execute(
                "SELECT seq,body FROM library_replica WHERE seq>? ORDER BY seq LIMIT 16",
                (after,),
            ).fetchall()
        return jsonify(
            changes=[json.loads(row["body"]) for row in rows],
            cursor=rows[-1]["seq"] if rows else after,
        )
