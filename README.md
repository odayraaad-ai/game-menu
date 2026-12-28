# GAME MENU

A free game launcher for Windows 10 and 11, made for me and my friends.
Discord: **8go6**

[العربية تحت](#العربية)

## What it does

- Opens games (Roblox, Rocket League, Fortnite, ROB RUN, For Honor and others found in Steam and Epic) through their own launcher or shortcut.
- Before a game opens it closes the browser, and with some tweaks other heavy background programs too.
- Applies Windows tweaks when you press a button. The old values are saved first, and each tweak has an undo button.
- Shows information about the PC: hardware, drivers, errors, network.
- Finds TPM and Secure Boot problems and shows how to fix them. It cannot turn them on by itself and does not fake them: that is done by hand in the BIOS.
- Virus check: asks Windows Defender to look at a file, a folder or the running programs, and shows signature, origin and tricky names. It only looks; Windows removes something only after you agree. The quick check of the whole PC is Windows' own, and there Windows removes what it finds.
- Optional extras, off until you turn them on: an FPS / CPU / GPU / RAM / ping counter, and an aim dot.
- **One-tap boost on every game**: pressing Play on any game now always closes heavy background programs (torrents, emulators, Teams/Skype, overlays, wallpaper apps, GameBar), frees memory and sets the power plan before the game opens — the strongest cleanup, for every game, not just when a tweak pack is installed. Discord, Crosshair X and the game's own launcher are left running. Everything it closes can simply be reopened.
- An **NVIDIA box**: one button sets the card to maximum performance (power mode) and runs your games on the NVIDIA GPU, so the card stops down-clocking and stuttering. It downloads nothing (it uses NVIDIA's own driver), causes no ban, and a second button puts everything back to normal. Shown only on PCs that have an NVIDIA card.
- A **live video wallpaper**: pick a video or paste a direct video link and it plays behind the desktop icons, muted and looping. It is off by default, the menu turns it off while a game is open, and turning it off brings the normal wallpaper straight back. It uses Windows' own player and changes no setting.
- Mouse pointers and wallpapers for Windows, and a page that takes a picture from a link you paste, saves it as a file or sets it as your wallpaper. The old pointer and wallpaper can be brought back.
- Sleeps while a game is running, so it uses almost no processor time. For ROB RUN it asks whether to close itself completely.

## What it does not do

- It does **not** change any ROB RUN or For Honor files.
- It does **not** read or write the memory of any game, and it does not inject anything into a game.
- It has **no** macros, scripts or automatic input. It never plays for you.
- It does **not** turn off antivirus, the firewall or Windows Update. One tweak only pauses search indexing and background downloads when a game opens, and they come back after a restart.
- It has **no** accounts and asks for no passwords.

## Good to know

- **Settings files of other games:** for Roblox, Fortnite and Rocket League, the menu can change the game's own settings file (graphics and frame limit), when you press a button or when you chose it for that game. You can undo it.
- **Counter and aim dot:** each is drawn by its own small window on top of the screen. The FPS number comes from Windows event tracing, not from the game. When ROB RUN is opened from the menu, both are hidden unless you turned them on in that game's profile.
- **Administrator:** the big tweaks, the FPS number, the restore point, some TPM fixes, and the virus check if Windows wants it ask for administrator rights. The menu itself runs without them.
- **Network:** it pings `1.1.1.1`, checks this repository for updates, and some pages (such as the DNS test and website status) contact other sites when you open them. The picture page downloads only the link you paste. It does not send your personal data anywhere.
- **Updates:** a new version is installed only if its SHA-256 matches `version.txt`.
- **No official approval:** this project is not made or approved by any of these games. Follow each game's rules.

## Use

Download `GAME_MENU.exe` **or** `GAME_MENU.bat` and open it. You need only one; both are the same menu and get the same updates.

- `GAME_MENU.bat`: the whole program in one text file, so anyone can read it.
- `GAME_MENU.exe`: a small starter with that same `.bat` stored inside it. Its code is in `launcher.cs`. It is not signed, so Windows may show a warning. If you are not sure, use the `.bat`.

To undo everything: press **Undo** on the tweaks you turned on, then delete the file.

---

<div dir="rtl">

## العربية

منيو ألعاب مجاني لويندوز 10 و 11، سويته لي ولأصحابي.

**وش يسوي**
- يفتح الألعاب من Steam و Epic أو من اختصارها.
- يسكّر المتصفح قبل اللعبة، ومع بعض التويكات يسكّر برامج ثقيلة ثانية.
- يطبّق تويكات للويندوز إذا ضغطت، ويحفظ القديم أول، ولكل تويك زر رجوع.
- يعرض معلومات الجهاز.
- يلقى مشاكل TPM و Secure Boot ويقولك الحل. ما يشغّلهم بنفسه وما يزوّرهم، لازم من البايوس.
- كشف الفايروسات: يخلي حماية ويندوز تفحص ملف أو مجلد أو البرامج الشغالة، ويبيّن التوقيع والمصدر. ما يشيل شي إلا إذا وافقت.
- فيه عداد ونقطة إيم، طافيين لين تشغّلهم.
- تخفيف بضغطة لكل لعبة: أول ما تضغط “العب” على أي لعبة، يسكّر كل برنامج ثقيل بالخلفية (تورنت، محاكيات، تيمز/سكايب، الأوفرلايات، برامج الخلفيات، GameBar) ويفضي الرام ويضبط الطاقة قبل ما تفتح اللعبة — أقوى تنظيف، ولكل الألعاب. يخلّي ديسكورد وكروس هير والruncher حق اللعبة شغالين، وكل اللي يسكّره ترجّعه بفتحه.
- خانة نفيديا: بضغطة تخلّي الكرت على أقصى أداء وتحط ألعابك على كرت نفيديا، عشان ما يعلّق. ما ينزّل شي، ما يسوي باند، وفيه زر يرجّع كل شي عادي. تبان بس للي عنده كرت نفيديا.
- خلفية فيديو حية: تختار فيديو أو تلصق رابط فيديو، ويشتغل ورا سطح المكتب بدون صوت ويدور. طافي من البداية، ويطفى وقت اللعب، وأول ما توقّفه ترجع خلفيتك.
- فيه أشكال ماوس وخلفيات للويندوز، وصفحة تاخذ صورة من رابط تلصقه وتحفظها ملف أو تحطها خلفية.
- قبل روب ران يسألك إذا تبي المنيو يتسكّر كامل.

**وش ما يسوي**
- ما يغيّر ملفات ROB RUN ولا For Honor.
- ما يقرا ولا يغيّر ذاكرة أي لعبة، وما يدخل فيها شي.
- ما فيه ماكرو ولا شي يلعب عنك.
- ما يطفي الحماية ولا الجدار الناري ولا تحديث ويندوز.
- ما فيه حسابات ولا كلمات سر.

**كيف تفتحه**
- نزّل `GAME_MENU.exe` أو `GAME_MENU.bat`، واحد منهم يكفي. نفس المنيو ونفس التحديثات.
- الـ exe ما عليه توقيع شركة، فممكن ويندوز ينبهك.

**انتبه**
- في روبلوكس وفورت نايت وروكيت ليق يقدر يغيّر ملف الإعدادات حق اللعبة إذا طلبت، ويرجع.
- المنيو مو من شركات الألعاب ولا موافقين عليه رسمياً. اتبع قوانين كل لعبة.

</div>
