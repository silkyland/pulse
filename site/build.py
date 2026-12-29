#!/usr/bin/env python3
"""Writes public/index.html (English) and public/th/index.html (Thai) from one template.
Run: python3 site/build.py"""
from pathlib import Path

ROOT = Path(__file__).parent / "public"
REPO = "https://github.com/silkyland/pulse"
SITE = "https://pulse.devded.com"

EN = dict(
    lang="en", path="/", other="/th/", other_label="ไทย", other_lang="th",
    title="Pulse, a process manager for Mac",
    desc="See what is using your Mac's processor, memory and network, and quit it. Free, in English and Thai.",
    skip="Skip to content", source="Source on GitHub",
    h1="A process manager for Mac that explains itself",
    lead="Pulse shows what is using your processor, memory and network, says whether that is a problem, and lets you quit it.",
    download="Download for Mac", facts="Free. macOS 15 or later, Apple silicon. Notarized by Apple.",
    alt_overview="Pulse Overview: processor load as a strip chart, memory, network and the busiest processes",
    apps_h="Chrome is one app here, all its processes included",
    apps_p="Browsers and chat apps run dozens of helper processes. Pulse adds them up under the app they belong to, so you can see which app to close. Every single process is still there in its own list, with search on ⌘F.",
    apps_alt="Applications screen with one card per app, showing total processor and memory use", apps_img="applications",
    mem_h="Memory, with the jargon translated",
    mem_p="Wired, compressed and cached memory each get a one-line explanation. The pressure reading tells you if your Mac is short of memory, because a high “used” number on its own is normal.",
    mem_alt="Memory screen with a stacked bar and a plain description of each kind of memory",
    net_h="Which app is using the network",
    net_p="Live download and upload for each app, and the connections it has open. Pulse collects this only while you are looking at it.",
    net_alt="Network screen listing apps with their connections, download and upload speed",
    quit_h="Quitting tells you what you will lose",
    quit_p="Force quitting asks first and names the consequence. Processes that keep macOS running carry their own warning. For anything owned by the system, macOS asks for your password; Pulse never sees it.",
    quit_alt="Dialog: Force quit DemoProcess? It closes instantly, with no chance to save.",
    more_h="Before you install",
    more=[("Your data stays on your Mac", "Pulse has no account and no analytics, and makes no internet connections of its own."),
          ("It lives in the menu bar", "Processor load stays visible after you close the window. Click it for the five busiest processes."),
          ("It is not on the App Store", "Apple's sandbox does not let an app read other processes, so Pulse is a direct download. Unzip it and move it to Applications."),
          ("English and Thai", "Switch at the bottom of the sidebar. The whole app changes at once.")],
    sup_h="Pulse is free. Beer is welcome.",
    sup_p="Pulse is made by one developer, Bundit Nuntates. If it saved you a restart, you can pay for a round.",
    beer="Buy me a beer", paypal="Send with PayPal", issues="Report a problem",
)
TH = dict(
    lang="th", path="/th/", other="/", other_label="English", other_lang="en",
    title="Pulse แอปจัดการโปรเซสสำหรับ Mac",
    desc="ดูว่าอะไรกำลังใช้ CPU หน่วยความจำ และเน็ตของ Mac แล้วสั่งปิดได้เลย ใช้ฟรี มีภาษาไทย",
    skip="ข้ามไปที่เนื้อหา", source="ดูโค้ดบน GitHub",
    h1="แอปดูโปรเซสบน Mac ที่อธิบายให้เข้าใจ",
    lead="Pulse บอกว่าอะไรกำลังใช้ CPU หน่วยความจำ และเน็ต บอกด้วยว่าน่าห่วงไหม แล้วสั่งปิดได้จากตรงนั้น",
    download="ดาวน์โหลดสำหรับ Mac", facts="ใช้ฟรี ต้องใช้ macOS 15 ขึ้นไป ชิป Apple ผ่านการตรวจจาก Apple แล้ว",
    alt_overview="หน้าภาพรวมของ Pulse แสดงกราฟโหลดโปรเซสเซอร์ หน่วยความจำ เครือข่าย และโปรเซสที่ใช้งานหนักที่สุด",
    apps_h="Chrome นับเป็นแอปเดียว รวมโปรเซสลูกให้ครบ",
    apps_p="เบราว์เซอร์และแอปแชตเปิดโปรเซสย่อยไว้หลายสิบตัว Pulse รวมยอดไว้ใต้แอปเจ้าของ จึงรู้ทันทีว่าควรปิดแอปไหน ถ้าอยากดูทีละโปรเซสก็มีรายการเต็ม ค้นหาได้ด้วย ⌘F",
    apps_alt="หน้าแอปพลิเคชัน แสดงการ์ดของแต่ละแอปพร้อม CPU และหน่วยความจำรวม", apps_img="applications-th",
    mem_h="หน่วยความจำ พร้อมคำแปลศัพท์เทคนิค",
    mem_p="Wired, Compressed และ Cached มีคำอธิบายสั้น ๆ กำกับทุกตัว ส่วนมาตรวัดแรงกดดันบอกว่าเครื่องขาดหน่วยความจำจริงหรือไม่ เพราะตัวเลข “ใช้ไป” ที่สูงอย่างเดียวถือว่าปกติ",
    mem_alt="หน้าหน่วยความจำ แสดงแถบสัดส่วนและคำอธิบายของหน่วยความจำแต่ละชนิด",
    net_h="รู้ว่าแอปไหนกำลังใช้เน็ต",
    net_p="ดูความเร็วดาวน์โหลดและอัปโหลดของแต่ละแอปแบบสด พร้อมการเชื่อมต่อที่เปิดอยู่ Pulse เก็บข้อมูลส่วนนี้เฉพาะตอนที่เปิดดูเท่านั้น",
    net_alt="หน้าเครือข่าย แสดงรายชื่อแอปพร้อมจำนวนการเชื่อมต่อและความเร็ว",
    quit_h="ก่อนปิด บอกให้รู้ว่าจะเสียอะไร",
    quit_p="การบังคับปิดจะถามก่อนและบอกผลที่ตามมา โปรเซสที่ macOS ขาดไม่ได้จะมีคำเตือนเฉพาะ ส่วนโปรเซสของระบบ macOS จะเป็นผู้ถามรหัสผ่านเอง Pulse ไม่เห็นรหัสของคุณ",
    quit_alt="กล่องยืนยันก่อนบังคับปิดโปรเซส",
    more_h="เรื่องที่ควรรู้ก่อนติดตั้ง",
    more=[("ข้อมูลอยู่ในเครื่องคุณ", "ไม่ต้องสมัครบัญชี ไม่มีระบบเก็บสถิติ และ Pulse ไม่เชื่อมต่ออินเทอร์เน็ตเอง"),
          ("อยู่บนเมนูบาร์", "ปิดหน้าต่างแล้วยังเห็นโหลด CPU อยู่ คลิกเพื่อดู 5 โปรเซสที่ใช้งานหนักที่สุด"),
          ("ไม่มีบน App Store", "Sandbox ของ Apple ไม่ให้แอปอ่านข้อมูลโปรเซสอื่น จึงต้องดาวน์โหลดตรง แตกไฟล์ zip แล้วย้ายไปไว้ใน Applications"),
          ("ภาษาไทยและอังกฤษ", "สลับได้ที่ด้านล่างของแถบข้าง เปลี่ยนทั้งแอปทันที")],
    sup_h="Pulse ใช้ฟรี แต่เลี้ยงเบียร์ได้",
    sup_p="Pulse ทำโดยนักพัฒนาคนเดียว คือ Bundit Nuntates ถ้าแอปช่วยให้คุณไม่ต้องรีสตาร์ตเครื่อง จะเลี้ยงสักแก้วก็ยินดี",
    beer="เลี้ยงเบียร์", paypal="ส่งผ่าน PayPal", issues="แจ้งปัญหา",
)

PAGE = """<!doctype html>
<html lang="{lang}">
<head>
<meta charset="utf-8">
<meta name="viewport" content="width=device-width, initial-scale=1">
<title>{title}</title>
<meta name="description" content="{desc}">
<link rel="canonical" href="{SITE}{path}">
<link rel="alternate" hreflang="{lang}" href="{SITE}{path}">
<link rel="alternate" hreflang="{other_lang}" href="{SITE}{other}">
<meta property="og:title" content="{title}">
<meta property="og:description" content="{desc}">
<meta property="og:url" content="{SITE}{path}">
<meta property="og:image" content="{SITE}/share.png">
<meta property="og:type" content="website">
<meta name="twitter:card" content="summary_large_image">
<meta name="theme-color" content="#141415">
<link rel="icon" href="/favicon.svg" type="image/svg+xml">
<link rel="stylesheet" href="/style.css">
</head>
<body>
<a class="skip" href="#main">{skip}</a>
<header class="bar wrap">
  <a class="brand" href="{path}"><img src="/favicon.svg" alt="" width="32" height="32">Pulse</a>
  <nav>
    <a href="{REPO}">GitHub</a>
    <a href="{other}" lang="{other_lang}" hreflang="{other_lang}">{other_label}</a>
  </nav>
</header>
<main id="main">
  <section class="hero wrap">
    <h1>{h1}</h1>
    <div class="intro">
      <p class="lead">{lead}</p>
      <a class="btn primary" href="{REPO}/releases/latest/download/Pulse.zip">{download}</a>
      <p class="facts">{facts}</p>
    </div>
    <img class="shot" src="/img/overview.webp" width="2000" height="1357" alt="{alt_overview}" fetchpriority="high">
  </section>
  <section class="row wrap">
    <div class="text"><h2>{apps_h}</h2><p>{apps_p}</p></div>
    <img class="shot" src="/img/{apps_img}.webp" width="2000" height="1357" alt="{apps_alt}" loading="lazy">
  </section>
  <section class="row wrap">
    <div class="text"><h2>{mem_h}</h2><p>{mem_p}</p></div>
    <img class="shot" src="/img/memory.webp" width="2000" height="1357" alt="{mem_alt}" loading="lazy">
  </section>
  <section class="row wrap">
    <div class="text"><h2>{net_h}</h2><p>{net_p}</p></div>
    <img class="shot" src="/img/network.webp" width="2000" height="1357" alt="{net_alt}" loading="lazy">
  </section>
  <section class="row wrap">
    <div class="text"><h2>{quit_h}</h2><p>{quit_p}</p></div>
    <img class="shot framed" src="/img/confirm.webp" width="1000" height="500" alt="{quit_alt}" loading="lazy">
  </section>
  <section class="notes wrap">
    <h2>{more_h}</h2>
    <dl>{notes}</dl>
  </section>
</main>
<footer>
  <div class="wrap support">
    <div><h2>{sup_h}</h2><p>{sup_p}</p></div>
    <div class="pay">
      <a class="btn primary" href="https://buymeacoffee.com/silkyland">{beer}</a>
      <a class="btn" href="https://paypal.me/nuntates">{paypal}</a>
    </div>
  </div>
  <div class="wrap legal">
    <span>© 2026 Bundit Nuntates, <a href="https://devded.com">Devded.com</a></span>
    <span><a href="{REPO}">{source}</a> <a href="{REPO}/issues">{issues}</a></span>
  </div>
</footer>
</body>
</html>
"""

for t in (EN, TH):
    notes = "".join(f"<div><dt>{a}</dt><dd>{b}</dd></div>" for a, b in t["more"])
    out = ROOT / t["path"].strip("/") / "index.html"
    out.parent.mkdir(parents=True, exist_ok=True)
    out.write_text(PAGE.format(REPO=REPO, SITE=SITE, notes=notes, **t))
    print("wrote", out.relative_to(ROOT.parent))
