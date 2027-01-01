#!/usr/bin/env python3
"""Máy chủ giả để xem giao diện mà không đụng ổ nào: không có lệnh hệ thống nào được chạy."""
import json, sys, time
from http.server import BaseHTTPRequestHandler, HTTPServer
bat_dau = None
O = [{"o": "/dev/nvme0n1", "maO": "A|512110190592", "ten": "SAMSUNG MZVLB512HAJQ", "dungLuong": 512110190592, "ngoai": False, "windows": True, "soPhanVung": 4, "lyDo": ""},
     {"o": "/dev/sdb", "maO": "B|1000204886016", "ten": "WD Blue SA510", "dungLuong": 1000204886016, "ngoai": False, "windows": False, "soPhanVung": 1, "lyDo": ""},
     {"o": "/dev/sdc", "maO": "C|16008609792", "ten": "SanDisk Ultra", "dungLuong": 16008609792, "ngoai": True, "windows": False, "soPhanVung": 1, "lyDo": "Quá nhỏ, cần ít nhất 32 GB"}]
class M(BaseHTTPRequestHandler):
    def log_message(self, *a): pass
    def tra(self, d):
        b = json.dumps(d).encode(); self.send_response(200); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self):
        t = 0 if bat_dau is None else min(100, int((time.time() - bat_dau) * 8))
        self.tra({"/o-dia": O, "/mui-gio": ["Asia/Bangkok", "Asia/Ho_Chi_Minh", "Asia/Tokyo"], "/tinh-trang": {"coSac": True, "uefi": True, "bietO": True, "tamTrong": 8, "tamTong": 9},
            "/tien-do": {"trangThai": "cho" if bat_dau is None else "xong" if t >= 100 else "dang", "phanTram": t, "buoc": "Chép PentaOS vào máy", "loi": ""}}[self.path])
    def do_POST(self):
        global bat_dau
        if self.path == "/cai": bat_dau = time.time()
        self.tra({"ok": True})
HTTPServer(("127.0.0.1", 3907), M).serve_forever()
