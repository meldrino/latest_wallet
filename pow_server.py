#!/usr/bin/env python3
"""
Simple Banano/Nano PoW server.
Runs on your laptop and accepts work_generate requests from the phone.

Usage:
    python pow_server.py

The phone calls http://192.168.1.101:7076 for work_generate.
Uses all CPU cores. For GPU support install the nano-work-server binary instead.
"""

import hashlib
import json
import os
import struct
import threading
from http.server import BaseHTTPRequestHandler, HTTPServer

# Number of worker threads — use all cores
NUM_THREADS = os.cpu_count() or 4
PORT = 7076


def verify_work(work_hex: str, hash_hex: str, threshold: int) -> bool:
    """Check if work meets threshold."""
    work_bytes = bytes.fromhex(work_hex)[::-1]  # little-endian
    hash_bytes = bytes.fromhex(hash_hex)
    h = hashlib.blake2b(work_bytes + hash_bytes, digest_size=8).digest()
    result = struct.unpack('<Q', h)[0]
    return result >= threshold


def generate_work(hash_hex: str, threshold: int) -> str:
    """Generate valid PoW for hash using multiple threads."""
    result = [None]
    stop_event = threading.Event()

    def worker(start: int, step: int):
        nonce = start
        hash_bytes = bytes.fromhex(hash_hex)
        while not stop_event.is_set():
            work_bytes = struct.pack('<Q', nonce & 0xFFFFFFFFFFFFFFFF)
            h = hashlib.blake2b(work_bytes + hash_bytes, digest_size=8).digest()
            val = struct.unpack('<Q', h)[0]
            if val >= threshold:
                if not stop_event.is_set():
                    stop_event.set()
                    result[0] = work_bytes[::-1].hex()
                return
            nonce += step

    threads = []
    for i in range(NUM_THREADS):
        t = threading.Thread(target=worker, args=(
            int.from_bytes(os.urandom(8), 'little'),
            NUM_THREADS
        ))
        t.daemon = True
        t.start()
        threads.append(t)

    for t in threads:
        t.join()

    return result[0]


class WorkHandler(BaseHTTPRequestHandler):

    def log_message(self, format, *args):
        print(f"[{self.address_string()}] {format % args}")

    def do_POST(self):
        length = int(self.headers.get('Content-Length', 0))
        body = self.rfile.read(length)

        try:
            data = json.loads(body)
        except json.JSONDecodeError:
            self.send_response(400)
            self.end_headers()
            self.wfile.write(b'{"error":"invalid json"}')
            return

        action = data.get('action')

        if action == 'work_generate':
            hash_hex = data.get('hash', '').upper()
            difficulty = data.get('difficulty', 'ffffff0000000000')
            threshold = int(difficulty, 16)

            print(f"Generating work for {hash_hex} (threshold: {difficulty})...")
            work = generate_work(hash_hex, threshold)
            print(f"Work found: {work}")

            response = json.dumps({'work': work, 'hash': hash_hex}).encode()
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.send_header('Content-Length', len(response))
            self.end_headers()
            self.wfile.write(response)

        else:
            response = json.dumps({'error': f'unsupported action: {action}'}).encode()
            self.send_response(200)
            self.send_header('Content-Type', 'application/json')
            self.end_headers()
            self.wfile.write(response)

    def do_GET(self):
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b'Banano PoW server running')


if __name__ == '__main__':
    print(f"Starting PoW server on port {PORT} with {NUM_THREADS} threads")
    print(f"Phone should call: http://192.168.1.101:{PORT}")
    print("Ctrl+C to stop\n")
    server = HTTPServer(('0.0.0.0', PORT), WorkHandler)
    try:
        server.serve_forever()
    except KeyboardInterrupt:
        print("\nStopped.")
