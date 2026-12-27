#!/usr/bin/env python3
import http.server
import socketserver
import json
import subprocess
import re
import socket
from concurrent.futures import ThreadPoolExecutor

PORT = 49152

VENDOR_MAP = {
    "4C:11:BF": "Hikvision / EZVIZ",
    "C0:56:E3": "Hikvision",
    "BC:AD:28": "Hikvision",
    "9C:B6:54": "Dahua Technology",
    "3C:EF:8C": "Dahua Technology",
    "E0:50:8B": "Dahua Technology",
    "A4:14:37": "EZVIZ Smart",
    "00:12:41": "Uniview",
    "48:DB:50": "Huawei Fiber Modem",
    "00:E0:FC": "Huawei Fiber Modem",
    "28:6E:D4": "Huawei Fiber Modem",
    "E4:68:A3": "Huawei Fiber Modem",
    "C0:25:E9": "TP-Link Router",
    "50:C7:BF": "TP-Link Router",
    "D8:0D:17": "TP-Link Router",
    "F0:18:98": "Apple (Mac / iPhone)",
    "AC:BC:32": "Apple (Mac / iPhone)",
    "A4:83:E7": "Apple (Mac / iPhone)",
    "DC:A9:04": "Apple (Mac / iPhone)",
    "38:01:95": "Samsung Device",
    "CC:B1:1A": "Samsung Device",
    "28:6C:07": "Xiaomi / Redmi",
    "64:CC:2E": "Xiaomi / Redmi",
}

def get_vendor(mac):
    return VENDOR_MAP.get(mac.upper()[:8], "Wi-Fi / LAN Client")

def get_network_info():
    gateway = ""
    iface = "en0"
    my_ip = ""
    wifi_name = "Connected Wi-Fi"
    try:
        out = subprocess.check_output(["route", "-n", "get", "default"], text=True, stderr=subprocess.DEVNULL)
        m_gw = re.search(r"gateway:\s*(\d+\.\d+\.\d+\.\d+)", out)
        m_if = re.search(r"interface:\s*([^\s]+)", out)
        if m_gw:
            gateway = m_gw.group(1)
        if m_if:
            iface = m_if.group(1)
    except Exception:
        pass

    try:
        my_ip = subprocess.check_output(["ipconfig", "getifaddr", iface], text=True, stderr=subprocess.DEVNULL).strip()
    except Exception:
        pass

    if not my_ip:
        try:
            s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM)
            s.connect(("8.8.8.8", 80))
            my_ip = s.getsockname()[0]
            s.close()
        except Exception:
            my_ip = "192.168.1.100"

    if not gateway and "." in my_ip:
        p = my_ip.split(".")
        gateway = f"{p[0]}.{p[1]}.{p[2]}.1"

    try:
        w_out = subprocess.check_output(["networksetup", "-getairportnetwork", iface], text=True, stderr=subprocess.DEVNULL)
        if ":" in w_out:
            wifi_name = w_out.split(":", 1)[1].strip()
        else:
            wifi_name = f"Active Wi-Fi ({iface})"
    except Exception:
        wifi_name = f"Active Wi-Fi ({iface})"

    return wifi_name, my_ip, gateway, iface

def fast_ping(ip):
    subprocess.run(["ping", "-c", "1", "-W", "200", ip], stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)

def check_ports(ip):
    target_ports = [80, 443, 554, 8000, 37777, 34567, 8080]
    open_ports = []
    for p in target_ports:
        try:
            with socket.create_connection((ip, p), timeout=0.12):
                open_ports.append(p)
        except Exception:
            pass
    return open_ports

def scan_network():
    wifi_name, my_ip, gateway, iface = get_network_info()
    parts = my_ip.split(".")
    subnet = ".".join(parts[:3]) if len(parts) == 4 else "192.168.1"
    devices = []
    seen = set()

    if len(parts) == 4:
        seen.add(my_ip)
        devices.append({
            "id": my_ip,
            "ip": my_ip,
            "mac": f"THIS-MACBOOK ({iface})",
            "hostName": "This MacBook (Scanner Host)",
            "brand": "Apple MacBook",
            "model": wifi_name,
            "deviceType": "Client",
            "discoveryProtocol": "Local Wi-Fi Adapter",
            "openPorts": [],
            "isActivated": True,
            "gateway": gateway,
        })

        ips = [f"{subnet}.{i}" for i in range(1, 255)]
        with ThreadPoolExecutor(max_workers=128) as ex:
            ex.map(fast_ping, ips)

        try:
            arp_out = subprocess.check_output(["arp", "-a"], text=True, stderr=subprocess.DEVNULL)
            for line in arp_out.splitlines():
                m = re.search(r"^([^\s]+)\s+\((\d+\.\d+\.\d+\.\d+)\)\s+at\s+([0-9a-fA-F:]+)", line.strip())
                if not m:
                    continue
                raw_host, ip, raw_mac = m.group(1), m.group(2), m.group(3)
                if "incomplete" in raw_mac or "ff:ff:ff" in raw_mac.lower() or ip.endswith(".255"):
                    continue
                if not ip.startswith(subnet + "."):
                    continue
                clean_mac = ":".join(seg.zfill(2).upper() for seg in raw_mac.split(":"))
                if ip not in seen:
                    seen.add(ip)
                    ports = check_ports(ip)
                    vendor = get_vendor(clean_mac)
                    is_modem = (ip == gateway)
                    is_cam = any(p in ports for p in [554, 8000, 37777, 34567]) or any(
                        b in vendor for b in ["Hikvision", "Dahua", "EZVIZ", "Uniview"]
                    )
                    brand = (
                        ("Fiber Modem / Gateway" if vendor == "Wi-Fi / LAN Client" else vendor)
                        if is_modem
                        else ("Hikvision / EZVIZ" if 8000 in ports else ("Dahua Technology" if 37777 in ports else vendor))
                    )
                    devices.append({
                        "id": ip,
                        "ip": ip,
                        "mac": clean_mac,
                        "hostName": f"Main Modem / Router ({raw_host})" if is_modem else (f"Device-{ip}" if raw_host == "?" else raw_host),
                        "brand": brand,
                        "model": f"Gateway ({gateway})" if is_modem else ("IP Camera / NVR" if is_cam else "Wi-Fi Client"),
                        "deviceType": "Router" if is_modem else ("IPC" if is_cam else "Client"),
                        "discoveryProtocol": "Real Wi-Fi ARP + TCP",
                        "openPorts": ports,
                        "isActivated": True,
                        "gateway": gateway,
                    })
        except Exception:
            pass

    return {
        "wifiName": wifi_name,
        "myIp": my_ip,
        "gatewayIp": gateway,
        "subnetRange": f"{subnet}.1-254",
        "interfaceName": iface,
        "devices": devices,
    }

class BridgeHandler(http.server.BaseHTTPRequestHandler):
    def _send_cors(self):
        self.send_response(200)
        self.send_header("Content-Type", "application/json")
        self.send_header("Access-Control-Allow-Origin", "*")
        self.send_header("Access-Control-Allow-Methods", "GET, POST, OPTIONS")
        self.send_header("Access-Control-Allow-Headers", "*")
        self.send_header("Access-Control-Allow-Private-Network", "true")
        self.end_headers()

    def do_OPTIONS(self):
        self._send_cors()

    def do_GET(self):
        self._send_cors()
        if self.path.startswith("/scan"):
            data = scan_network()
            self.wfile.write(json.dumps(data).encode("utf-8"))
        else:
            wifi_name, my_ip, gateway, iface = get_network_info()
            parts = my_ip.split(".")
            subnet = ".".join(parts[:3]) if len(parts) == 4 else "192.168.1"
            self.wfile.write(json.dumps({
                "status": "online",
                "wifiName": wifi_name,
                "myIp": my_ip,
                "gatewayIp": gateway,
                "subnetRange": f"{subnet}.1-254",
            }).encode("utf-8"))

    def log_message(self, format, *args):
        return

class ReusableTCPServer(socketserver.ThreadingMixIn, socketserver.TCPServer):
    allow_reuse_address = True

if __name__ == "__main__":
    with ReusableTCPServer(("0.0.0.0", PORT), BridgeHandler) as httpd:
        print(f"KR9 Fast Python Bridge active on http://localhost:{PORT}", flush=True)
        httpd.serve_forever()
