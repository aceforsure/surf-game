"""A small pretend UPnP router for port_test.gd. It answers on this computer only, and writes each request to --log."""
import argparse, re, socket, threading, time
from http.server import BaseHTTPRequestHandler, ThreadingHTTPServer
a = argparse.ArgumentParser()
a.add_argument("ip"); a.add_argument("--wan", default="81.2.69.142"); a.add_argument("--take", action="append", default=[])
a.add_argument("--refuse", action="store_true"); a.add_argument("--permanent-only", action="store_true")
a.add_argument("--no-query", action="store_true"); a.add_argument("--log", default="/dev/stdout")
a.add_argument("--slow", type=float, default=0); a.add_argument("--ssdp-delay", type=float, default=0)
a = a.parse_args()
maps = {}
for t in a.take:
    port, rest = t.split("="); c, ip, d = rest.split(":"); maps[int(port)] = (c, int(ip), d)
SVC = "urn:schemas-upnp-org:service:WANIPConnection:1"
IGD = "urn:schemas-upnp-org:device:InternetGatewayDevice:1"
logfile = open(a.log, "w")
def log(*x): print(*x, file=logfile, flush=True)
DESC = f"""<?xml version="1.0"?><root xmlns="urn:schemas-upnp-org:device-1-0"><specVersion><major>1</major><minor>0</minor></specVersion>
<device><deviceType>{IGD}</deviceType><friendlyName>Fake</friendlyName><manufacturer>x</manufacturer><modelName>x</modelName><UDN>uuid:1</UDN><deviceList><device>
<deviceType>urn:schemas-upnp-org:device:WANDevice:1</deviceType><UDN>uuid:2</UDN>
<serviceList><service><serviceType>urn:schemas-upnp-org:service:WANCommonInterfaceConfig:1</serviceType><serviceId>urn:upnp-org:serviceId:WANCommonIFC1</serviceId><controlURL>/cif</controlURL><eventSubURL>/e</eventSubURL><SCPDURL>/s</SCPDURL></service></serviceList>
<deviceList><device><deviceType>urn:schemas-upnp-org:device:WANConnectionDevice:1</deviceType><UDN>uuid:3</UDN>
<serviceList><service><serviceType>{SVC}</serviceType><serviceId>urn:upnp-org:serviceId:WANIPConn1</serviceId><controlURL>/ctl</controlURL><eventSubURL>/e2</eventSubURL><SCPDURL>/s2</SCPDURL></service></serviceList>
</device></deviceList></device></deviceList></device></root>"""
class H(BaseHTTPRequestHandler):
    def log_message(self, *x): pass
    def send(self, code, body):
        b = body.encode(); self.send_response(code); self.send_header("Content-Type", "text/xml"); self.send_header("Content-Length", str(len(b))); self.end_headers(); self.wfile.write(b)
    def do_GET(self): self.send(200, DESC)
    def err(self, n, t): log("  -> error", n, t); self.send(500, f'<?xml version="1.0"?><s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/"><s:Body><s:Fault><faultcode>s:Client</faultcode><faultstring>UPnPError</faultstring><detail><UPnPError xmlns="urn:schemas-upnp-org:control-1-0"><errorCode>{n}</errorCode><errorDescription>{t}</errorDescription></UPnPError></detail></s:Fault></s:Body></s:Envelope>')
    def do_POST(self):
        body = self.rfile.read(int(self.headers["Content-Length"])).decode()
        act = self.headers["SOAPAction"].strip('"').split("#")[1]
        g = lambda k: (re.search(f"<{k}[^>]*>(.*?)</{k}>", body) or [None, ""])[1]
        if a.slow: time.sleep(a.slow)
        out = {}
        if act == "GetExternalIPAddress": out = {"NewExternalIPAddress": a.wan}
        elif act == "GetStatusInfo": out = {"NewConnectionStatus": "Connected", "NewLastConnectionError": "ERROR_NONE", "NewUptime": "99"}
        else:
            p = int(g("NewExternalPort")); log(act, p, g("NewProtocol"), g("NewInternalClient"), g("NewInternalPort"), g("NewPortMappingDescription"), g("NewLeaseDuration"))
            if act == "AddPortMapping":
                if a.refuse: return self.err(606, "Action not authorized")
                if a.permanent_only and g("NewLeaseDuration") != "0": return self.err(725, "OnlyPermanentLeasesSupported")
                if p in maps and maps[p][0] != g("NewInternalClient"): return self.err(718, "ConflictInMappingEntry")
                maps[p] = (g("NewInternalClient"), int(g("NewInternalPort")), g("NewPortMappingDescription"))
            elif act == "DeletePortMapping":
                if p not in maps: return self.err(714, "NoSuchEntryInArray")
                del maps[p]
            elif act == "GetSpecificPortMappingEntry":
                if a.no_query: return self.err(401, "Invalid Action")
                if p not in maps: return self.err(714, "NoSuchEntryInArray")
                c, i, d = maps[p]; out = {"NewInternalPort": i, "NewInternalClient": c, "NewEnabled": 1, "NewPortMappingDescription": d, "NewLeaseDuration": 0}
            else: return self.err(401, "Invalid Action")
            log("  maps now", maps)
        self.send(200, f'<?xml version="1.0"?><s:Envelope xmlns:s="http://schemas.xmlsoap.org/soap/envelope/" s:encodingStyle="http://schemas.xmlsoap.org/soap/encoding/"><s:Body><u:{act}Response xmlns:u="{SVC}">' + "".join(f"<{k}>{v}</{k}>" for k, v in out.items()) + f"</u:{act}Response></s:Body></s:Envelope>")
srv = ThreadingHTTPServer((a.ip, 5431), H); threading.Thread(target=srv.serve_forever, daemon=True).start()
s = socket.socket(socket.AF_INET, socket.SOCK_DGRAM); s.setsockopt(socket.SOL_SOCKET, socket.SO_REUSEADDR, 1)
s.bind(("", 1900)); s.setsockopt(socket.IPPROTO_IP, socket.IP_ADD_MEMBERSHIP, socket.inet_aton("239.255.255.250") + socket.inet_aton(a.ip))
log("router up on", a.ip)
def answer(st, who):
    time.sleep(a.ssdp_delay)
    s.sendto(f"HTTP/1.1 200 OK\r\nCACHE-CONTROL: max-age=120\r\nST: {st}\r\nUSN: uuid:1::{st}\r\nEXT:\r\nSERVER: fake\r\nLOCATION: http://{a.ip}:5431/desc.xml\r\n\r\n".encode(), who)
while True:
    d, who = s.recvfrom(4096); d = d.decode(errors="replace")
    st = (re.search(r"(?im)^ST: *(\S+)", d) or [None, ""])[1]
    log("M-SEARCH", who, st)
    if st in (IGD, "upnp:rootdevice", "ssdp:all", SVC): threading.Thread(target=answer, args=(st, who)).start()
