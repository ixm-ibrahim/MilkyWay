"""Milky Way v2 harness server.

Serves the repo root (so the harness page can fetch the Shadertoy tab files from
root or v1/), accepts POSTed PNG captures into harness/captures/, and exposes
/mtimes for the harness page's live-reload polling.
"""
import base64
import json
import os
import re
from http.server import ThreadingHTTPServer, SimpleHTTPRequestHandler

HARNESS_DIR = os.path.dirname(os.path.abspath(__file__))
REPO_ROOT = os.path.dirname(HARNESS_DIR)
CAPTURE_DIR = os.path.join(HARNESS_DIR, 'captures')
PHASES_DIR = os.path.join(HARNESS_DIR, 'phases')
PORT = 8932

SHADER_DIRS = ['', 'v1', 'v2']  # relative to repo root; '' = root
SHADER_FILES = ['Common.glsl', 'Buffer A.glsl', 'Buffer B.glsl',
                'Buffer C.glsl', 'Buffer D.glsl', 'Image.glsl']


class Handler(SimpleHTTPRequestHandler):
    def __init__(self, *args, **kwargs):
        super().__init__(*args, directory=REPO_ROOT, **kwargs)

    def end_headers(self):
        # no-store so shader edits and fresh captures are never cached
        self.send_header('Cache-Control', 'no-store')
        super().end_headers()

    def do_GET(self):
        if self.path in ('', '/'):
            self.send_response(302)
            self.send_header('Location', '/harness/index.html')
            self.end_headers()
            return
        if self.path.startswith('/refs'):
            exts = ('.png', '.jpg', '.jpeg', '.gif')
            listing = {}
            for sub in ('references', 'captures'):
                folder = os.path.join(HARNESS_DIR, sub)
                names = []
                if os.path.isdir(folder):
                    names = sorted(f for f in os.listdir(folder) if f.lower().endswith(exts))
                listing[sub] = names
            body = json.dumps(listing).encode()
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.send_header('Content-Length', str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        if self.path.startswith('/snapshots'):
            # tuning snapshots saved to disk (harness/snapshot-*.txt) — the
            # page merges these into its snapshot dropdown so snapshots are
            # portable across browsers/sessions
            names = sorted(f for f in os.listdir(HARNESS_DIR)
                           if f.startswith('snapshot-') and f.endswith('.txt'))
            body = json.dumps(names).encode()
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.send_header('Content-Length', str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        if self.path.startswith('/phases'):
            # per-phase tuning definitions (harness/phases/*.js), filename order
            names = []
            if os.path.isdir(PHASES_DIR):
                names = sorted(f for f in os.listdir(PHASES_DIR) if f.endswith('.js'))
            body = json.dumps(names).encode()
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.send_header('Content-Length', str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        if self.path.startswith('/mtimes'):
            data = {}
            for d in SHADER_DIRS:
                for f in SHADER_FILES:
                    p = os.path.join(REPO_ROOT, d, f)
                    if os.path.exists(p):
                        key = (d + '/' + f) if d else f
                        data[key] = os.path.getmtime(p)
            # phase files count as shader-adjacent: editing one must reload the
            # page (sliders/graphs are baked into the compiled uniform block)
            if os.path.isdir(PHASES_DIR):
                for f in sorted(os.listdir(PHASES_DIR)):
                    if f.endswith('.js'):
                        data['phases/' + f] = os.path.getmtime(os.path.join(PHASES_DIR, f))
            body = json.dumps(data).encode()
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.send_header('Content-Length', str(len(body)))
            self.end_headers()
            self.wfile.write(body)
            return
        super().do_GET()

    def do_POST(self):
        length = int(self.headers.get('Content-Length', 0))
        body = self.rfile.read(length).decode('utf-8')
        if self.path.startswith('/tune'):
            # tuning-panel export: plain #define text, for baking back into Common
            try:
                payload = json.loads(body)
                name = re.sub(r'[^A-Za-z0-9._-]', '_', payload.get('name', 'tuned-values.txt'))
                if not name.endswith('.txt'):
                    name += '.txt'
                path = os.path.join(HARNESS_DIR, name)
                with open(path, 'w', encoding='utf-8') as f:
                    f.write(payload.get('text', ''))
                resp = json.dumps({'ok': True, 'path': path}).encode()
                self.send_response(200)
            except Exception as e:
                resp = json.dumps({'ok': False, 'error': str(e)}).encode()
                self.send_response(400)
            self.send_header('Content-Type', 'application/json')
            self.send_header('Content-Length', str(len(resp)))
            self.end_headers()
            self.wfile.write(resp)
            return
        try:
            payload = json.loads(body)
            name = re.sub(r'[^A-Za-z0-9._-]', '_', payload.get('name', 'frame'))
            if not (name.endswith('.png') or name.endswith('.jpg')):
                name += '.png'
            data = payload['dataURL'].split(',', 1)[1]
            # 'captures' (default) or 'references' — generated reference assets
            # (blurred copy, grid overlay) land next to the downloaded ones
            sub = payload.get('dir', 'captures')
            out_dir = os.path.join(HARNESS_DIR, 'references' if sub == 'references' else 'captures')
            os.makedirs(out_dir, exist_ok=True)
            path = os.path.join(out_dir, name)
            with open(path, 'wb') as f:
                f.write(base64.b64decode(data))
            resp = json.dumps({'ok': True, 'path': path}).encode()
            self.send_response(200)
        except Exception as e:  # report parse/write failures to the page
            resp = json.dumps({'ok': False, 'error': str(e)}).encode()
            self.send_response(400)
        self.send_header('Content-Type', 'application/json')
        self.send_header('Content-Length', str(len(resp)))
        self.end_headers()
        self.wfile.write(resp)


if __name__ == '__main__':
    print(f'harness server: http://127.0.0.1:{PORT}/harness/index.html (root={REPO_ROOT})')
    ThreadingHTTPServer(('127.0.0.1', PORT), Handler).serve_forever()
