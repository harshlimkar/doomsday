import os
import base64
import subprocess
import pymupdf

POSTER_PATH = r"c:\Users\harsh\doomsday\FINAL_RELEASE\doomsday_poster_bg.jpg"
LOGO_PATH = r"c:\Users\harsh\doomsday\app\assets\app_logo.png"
OUTPUT_HTML = r"c:\Users\harsh\doomsday\FINAL_RELEASE\instruction.html"
OUTPUT_PDF = r"c:\Users\harsh\doomsday\FINAL_RELEASE\Instruction.pdf"
OUTPUT_PREVIEW = r"c:\Users\harsh\doomsday\FINAL_RELEASE\instruction_preview.png"
CHROME_PATH = r"C:\Program Files\Google\Chrome\Application\chrome.exe"

with open(POSTER_PATH, "rb") as f:
    poster_b64 = base64.b64encode(f.read()).decode("utf-8")

with open(LOGO_PATH, "rb") as f:
    logo_b64 = base64.b64encode(f.read()).decode("utf-8")

html_content = f"""<!DOCTYPE html>
<html lang="en">
<head>
<meta charset="utf-8">
<title>Doomsday Watch - Quick Start Guide</title>
<style>
  @page {{
    size: A4 portrait;
    margin: 0;
  }}
  * {{
    box-sizing: border-box;
    margin: 0;
    padding: 0;
  }}
  html, body {{
    width: 210mm;
    height: 297mm;
    margin: 0;
    padding: 0;
    background-color: #06090e;
    font-family: -apple-system, BlinkMacSystemFont, "Segoe UI", Roboto, Helvetica, Arial, sans-serif;
    color: #F1F5F9;
    -webkit-print-color-adjust: exact;
    print-color-adjust: exact;
  }}

  /* Full bleed sheet with poster backdrop */
  .sheet {{
    position: relative;
    width: 210mm;
    height: 297mm;
    padding: 14mm 16mm 12mm 16mm;
    overflow: hidden;
    display: flex;
    flex-direction: column;
    justify-content: space-between;
  }}

  .bg-poster {{
    position: absolute;
    top: 0;
    left: 0;
    width: 100%;
    height: 100%;
    background-image: url('data:image/jpeg;base64,{poster_b64}');
    background-size: cover;
    background-position: center top;
    z-index: 0;
  }}

  .bg-overlay {{
    position: absolute;
    top: 0;
    left: 0;
    width: 100%;
    height: 100%;
    background: linear-gradient(180deg, 
      rgba(6, 9, 14, 0.82) 0%, 
      rgba(8, 12, 18, 0.86) 40%, 
      rgba(6, 9, 14, 0.90) 100%);
    z-index: 1;
  }}

  .content-layer {{
    position: relative;
    z-index: 2;
    display: flex;
    flex-direction: column;
    height: 100%;
    justify-content: space-between;
  }}

  /* Top Bar */
  .top-meta {{
    display: flex;
    justify-content: space-between;
    align-items: center;
    border-bottom: 1px solid rgba(255, 255, 255, 0.12);
    padding-bottom: 6px;
    font-size: 8pt;
    letter-spacing: 1.2px;
    text-transform: uppercase;
    color: #94A3B8;
  }}
  .top-meta strong {{
    color: #00E676;
    letter-spacing: 1.5px;
  }}

  /* Masthead */
  .masthead {{
    display: flex;
    align-items: center;
    gap: 14px;
    margin-top: 10px;
    margin-bottom: 10px;
  }}
  .app-icon {{
    width: 48px;
    height: 48px;
    border-radius: 12px;
    background: rgba(15, 23, 42, 0.8);
    border: 1px solid rgba(255, 255, 255, 0.15);
    display: flex;
    align-items: center;
    justify-content: center;
    padding: 3px;
  }}
  .app-icon img {{
    width: 100%;
    height: 100%;
    object-fit: contain;
  }}
  .masthead-titles h1 {{
    font-size: 20pt;
    font-weight: 800;
    letter-spacing: 0.8px;
    color: #00E676;
    line-height: 1.1;
  }}
  .masthead-titles p {{
    font-size: 9pt;
    color: #CBD5E1;
    margin-top: 2px;
  }}

  /* Clean, non-shining Card containers */
  .card {{
    background: rgba(11, 17, 26, 0.82);
    border: 1px solid rgba(255, 255, 255, 0.11);
    border-radius: 8px;
    padding: 10px 13px;
    box-shadow: none; /* No shining glow */
  }}

  /* Problem & Solution Row */
  .pair-row {{
    display: grid;
    grid-template-columns: 1fr 1fr;
    gap: 12px;
    margin-bottom: 10px;
  }}
  .pair-card {{
    background: rgba(11, 17, 26, 0.82);
    border: 1px solid rgba(255, 255, 255, 0.11);
    border-radius: 8px;
    padding: 9px 12px;
  }}
  .pair-card .badge-title {{
    font-size: 8pt;
    font-weight: 800;
    text-transform: uppercase;
    letter-spacing: 0.8px;
    margin-bottom: 4px;
  }}
  .title-problem {{
    color: #FF5252;
  }}
  .title-solution {{
    color: #00E676;
  }}
  .pair-card p {{
    font-size: 8.5pt;
    line-height: 1.35;
    color: #E2E8F0;
  }}

  /* 4 Steps Grid */
  .steps-grid {{
    display: grid;
    grid-template-columns: 1fr 1fr;
    gap: 12px;
    margin-bottom: 10px;
  }}
  .step-card {{
    background: rgba(11, 17, 26, 0.82);
    border: 1px solid rgba(255, 255, 255, 0.11);
    border-radius: 8px;
    padding: 10px 12px;
  }}
  .step-header {{
    display: flex;
    justify-content: space-between;
    align-items: center;
    margin-bottom: 6px;
    border-bottom: 1px solid rgba(255, 255, 255, 0.08);
    padding-bottom: 5px;
  }}
  .step-title {{
    font-size: 9.5pt;
    font-weight: 700;
    color: #FFFFFF;
  }}
  .step-badge {{
    font-size: 7pt;
    font-weight: 700;
    text-transform: uppercase;
    padding: 2px 6px;
    border-radius: 4px;
    letter-spacing: 0.5px;
    background: rgba(255, 255, 255, 0.08);
    color: #94A3B8;
    border: 1px solid rgba(255, 255, 255, 0.1);
  }}
  .badge-default {{
    color: #00E676;
    border-color: rgba(0, 230, 118, 0.3);
    background: rgba(0, 230, 118, 0.08);
  }}
  .step-list {{
    list-style: none;
    font-size: 8.2pt;
    line-height: 1.38;
    color: #CBD5E1;
  }}
  .step-list li {{
    margin-bottom: 3px;
    position: relative;
    padding-left: 12px;
  }}
  .step-list li::before {{
    content: "•";
    position: absolute;
    left: 2px;
    color: #64748B;
  }}
  .step-list strong {{
    color: #FFFFFF;
  }}
  .highlight-vibe {{
    color: #00E676;
    font-weight: 600;
  }}

  /* Alarm Stop Section */
  .stop-card {{
    background: rgba(11, 17, 26, 0.82);
    border: 1px solid rgba(255, 255, 255, 0.11);
    border-radius: 8px;
    padding: 9px 13px;
    margin-bottom: 10px;
  }}
  .stop-title {{
    font-size: 8pt;
    font-weight: 800;
    text-transform: uppercase;
    letter-spacing: 0.8px;
    color: #00E676;
    margin-bottom: 6px;
  }}
  .stop-methods {{
    display: grid;
    grid-template-columns: 1fr 1fr 1fr;
    gap: 10px;
    font-size: 8pt;
    line-height: 1.35;
    color: #CBD5E1;
  }}
  .stop-methods strong {{
    color: #FFFFFF;
    display: block;
    margin-bottom: 2px;
  }}
  .btn-label {{
    color: #FF5252;
    font-weight: 700;
  }}

  /* Pro-tips / Checklist Card */
  .tips-card {{
    background: rgba(11, 17, 26, 0.82);
    border: 1px solid rgba(255, 255, 255, 0.11);
    border-radius: 8px;
    padding: 9px 13px;
    margin-bottom: 8px;
  }}
  .tips-title {{
    font-size: 8pt;
    font-weight: 800;
    text-transform: uppercase;
    letter-spacing: 0.8px;
    color: #FFB300;
    margin-bottom: 6px;
  }}
  .tips-grid {{
    display: grid;
    grid-template-columns: 1fr 1fr;
    gap: 12px;
    font-size: 8pt;
    line-height: 1.35;
    color: #CBD5E1;
  }}
  .tips-grid strong {{
    color: #FFFFFF;
  }}

  /* Running Footer */
  .footer {{
    border-top: 1px solid rgba(255, 255, 255, 0.12);
    padding-top: 5px;
    display: flex;
    justify-content: space-between;
    font-size: 7.2pt;
    color: #64748B;
    text-transform: uppercase;
    letter-spacing: 0.8px;
  }}
  .footer strong {{
    color: #00E676;
  }}
</style>
</head>
<body>

<div class="sheet">
  <div class="bg-poster"></div>
  <div class="bg-overlay"></div>

  <div class="content-layer">

    <!-- Top Running Header -->
    <div class="top-meta">
      <div><strong>DOOMSDAY WATCH</strong> &bull; CHENNAI THEATRICAL PREMIERE</div>
      <div>1-PAGE QUICK START GUIDE</div>
    </div>

    <!-- Masthead -->
    <div class="masthead">
      <div class="app-icon">
        <img src="data:image/png;base64,{logo_b64}" alt="Logo">
      </div>
      <div class="masthead-titles">
        <h1>DOOMSDAY WATCH</h1>
        <p>Autonomous Ticket Radar &bull; Chennai Opening Premiere</p>
      </div>
    </div>

    <!-- The Problem & The Solution -->
    <div class="pair-row">
      <div class="pair-card">
        <div class="badge-title title-problem">THE PROBLEM</div>
        <p>Chennai tickets for Avengers: Doomsday sell out in under 2 minutes. Checking booking apps manually 24/7 is impossible.</p>
      </div>
      <div class="pair-card">
        <div class="badge-title title-solution">THE SOLUTION</div>
        <p>Doomsday Watch monitors cinemas every 30 seconds automatically and wakes your phone with instant alarms the moment tickets drop.</p>
      </div>
    </div>

    <!-- 4 Core Steps -->
    <div class="steps-grid">

      <!-- Step 1 -->
      <div class="step-card">
        <div class="step-header">
          <div class="step-title">1. Install on Phone</div>
          <div class="step-badge">EASY SETUP</div>
        </div>
        <ul class="step-list">
          <li>Copy <strong>DoomsdayWatch.apk</strong> to phone & tap to install.</li>
          <li>If Android asks, tap <em>Allow from this source</em>.</li>
          <li>Allow <strong>Notifications</strong> so alarms can wake your screen.</li>
          <li>Set Battery to <strong>Unrestricted</strong> so phone never silences it.</li>
        </ul>
      </div>

      <!-- Step 2 -->
      <div class="step-card">
        <div class="step-header">
          <div class="step-title">2. Fast Sign In</div>
          <div class="step-badge">5 SECONDS</div>
        </div>
        <ul class="step-list">
          <li>Type your Name and 10-digit Phone Number.</li>
          <li>Tap <strong>Continue to Live Monitor</strong>.</li>
          <li>No passwords, no OTP waiting, no email needed.</li>
          <li>Admin phone reveals password box for admin dashboard.</li>
        </ul>
      </div>

      <!-- Step 3 -->
      <div class="step-card">
        <div class="step-header">
          <div class="step-title">3. How Alerts Work</div>
          <div class="step-badge badge-default">VIBRATION DEFAULT</div>
        </div>
        <ul class="step-list">
          <li><strong>Vibration by Default:</strong> Phone vibrates urgently on drops.</li>
          <li><strong>Want Siren Sound?</strong> Tap Menu icon (top right) & pick:</li>
          <li><span class="highlight-vibe">Vibrate Only (Default)</span> — silent vibration pattern.</li>
          <li><strong>Sound + Vibration</strong> or <strong>Sound Only</strong> — loud X-Men siren.</li>
        </ul>
      </div>

      <!-- Step 4 -->
      <div class="step-card">
        <div class="step-header">
          <div class="step-title">4. One-Tap Booking</div>
          <div class="step-badge">INSTANT SEATS</div>
        </div>
        <ul class="step-list">
          <li><strong>FDFS Gold Card:</strong> Highlights 6:00 AM morning shows.</li>
          <li><strong>Seat Counters:</strong> Chips show open seats in real time.</li>
          <li>Tap any showtime to view format & venue specs.</li>
          <li>Tap <strong>Open in BookMyShow</strong> or <strong>District</strong> to grab seats!</li>
        </ul>
      </div>

    </div>

    <!-- How to Stop Alarm -->
    <div class="stop-card">
      <div class="stop-title">HOW TO STOP THE ALARM (3 WAYS)</div>
      <div class="stop-methods">
        <div>
          <strong>1. Lock Screen</strong>
          Tap red <span class="btn-label">STOP ALARM</span> button directly on your notification card.
        </div>
        <div>
          <strong>2. Inside App</strong>
          Tap bottom red bar <span class="btn-label">STOP ALARM / DISMISS VIBRATION</span>.
        </div>
        <div>
          <strong>3. Top Bar</strong>
          Tap red <span class="btn-label">STOP VIBE / OFF MUSIC</span> in top bar header.
        </div>
      </div>
    </div>

    <!-- Pro Tips -->
    <div class="tips-card">
      <div class="tips-title">PRO-TIPS FOR SUCCESS</div>
      <div class="tips-grid">
        <div>
          • <strong>Test Now:</strong> Tap <strong>TEST</strong> in top bar right now to feel the vibration alert.<br>
          • <strong>Night Mode:</strong> When sleeping, pick <em>Sound + Vibration</em> for loud siren wake-up.
        </div>
        <div>
          • <strong>Cloud Radar:</strong> Monitoring runs 24/7 in cloud even when laptop is turned off.<br>
          • <strong>Fast Checkout:</strong> Keep BookMyShow & District apps logged in with UPI ready.
        </div>
      </div>
    </div>

    <!-- Footer -->
    <div class="footer">
      <div><strong>DOOMSDAY WATCH</strong> &bull; Autonomous Radar &bull; Cloud-Powered &bull; Vibration Default</div>
      <div>Production Release v1.0 &bull; Single Sheet Guide</div>
    </div>

  </div>
</div>

</body>
</html>
"""

with open(OUTPUT_HTML, "w", encoding="utf-8") as f:
    f.write(html_content)

print(f"HTML written to {OUTPUT_HTML}")

# Print to PDF using Headless Chrome
file_url = "file:///" + OUTPUT_HTML.replace("\\", "/")
cmd = [
    CHROME_PATH,
    "--headless=new",
    "--disable-gpu",
    "--no-pdf-header-footer",
    f"--print-to-pdf={OUTPUT_PDF}",
    file_url
]

res = subprocess.run(cmd, capture_output=True, text=True)
print("Chrome stderr:", res.stderr)

doc = pymupdf.open(OUTPUT_PDF)
print("Generated PDF page count:", len(doc))
pix = doc[0].get_pixmap(dpi=150)
pix.save(OUTPUT_PREVIEW)
print(f"Saved preview PNG to {OUTPUT_PREVIEW}")
