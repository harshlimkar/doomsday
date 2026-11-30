import httpx

urls = [
    "https://doomsday-watch.web.app",
    "https://doomsday-watch.web.app/DoomsdayWatch.bin",
    "https://doomsday-watch.web.app/Instruction.pdf",
    "https://doomsday-watch.web.app/style.css",
    "https://doomsday-watch.web.app/main.js",
    "https://doomsday-watch.web.app/app_logo.png",
    "https://doomsday-watch.web.app/favicon.png",
    "https://doomsday-watch.web.app/background.jpg",
]

with httpx.Client(timeout=15.0, follow_redirects=True) as client:
    for u in urls:
        r = client.head(u)
        cl = r.headers.get("content-length", "unknown")
        ct = r.headers.get("content-type", "unknown")
        cd = r.headers.get("content-disposition", "none")
        print(f"{u.split('/')[-1] or 'root'} -> HTTP {r.status_code} | Size: {cl} bytes | Type: {ct} | Disposition: {cd}")
