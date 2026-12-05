using System;
using System.Collections.Generic;
using UnityEngine;
using UnityEngine.UI;

namespace Backroads
{
    /// <summary>Touch controls, HUD, minimap, full map, pause menu. Multitouch is read directly from Input.touches.</summary>
    public class Hud : MonoBehaviour
    {
        class Ctl
        {
            public string id;
            public RectTransform rt;
            public Image img;
            public Color baseCol;
            public bool held, overlay, enabled = true, noTint;
            public Action tap;
            public float pad = 0.15f;
            public float pulse;
        }

        Game game;
        CarController car;
        RectTransform safe, menuRoot, mapRoot;
        readonly List<Ctl> controls = new List<Ctl>();
        readonly Dictionary<int, Ctl> finger = new Dictionary<int, Ctl>();
        Ctl steerL, steerR, gas, brake, drift, resetCtl;
        Text speedText, unitText, gearText, clockText, foundText, areaText, toastText, discTitle, discBody, discCount;
        RectTransform miniMapRt, northRt, rpmBar;
        RawImage miniMap, bigMap;
        RectTransform bigArrow;
        readonly List<RectTransform> miniPins = new List<RectTransform>();
        readonly List<Text> miniPinText = new List<Text>();
        readonly List<RectTransform> bigPins = new List<RectTransform>();
        CanvasGroup toastGroup, discGroup, menuGroup, mapGroup, controlsGroup;
        float toastTime, discTime;
        bool menuOpen, mapOpen;
        float throttle, steerTilt;
        Text tiltLabel, unitsLabel, gfxLabel, dayLabel, soundLabel, hapticLabel;
        float areaTimer;
        Vector2 lastMouse;
        const float MiniSpan = 380f;

        public static Hud Create(Game g)
        {
            var go = new GameObject("HUD");
            var h = go.AddComponent<Hud>();
            h.game = g; h.car = g.car;
            UIKit.MakeCanvas(go, 10);
            h.Build();
            CarFx.Attach(g.car);
            g.car.Impact += i => { if (g.rig != null) g.rig.Shake(Mathf.Clamp01(i / 10f)); Haptics.Pulse(Mathf.RoundToInt(Mathf.Clamp(i * 6f, 20f, 70f)), Mathf.RoundToInt(Mathf.Clamp(i * 25f, 60f, 255f))); };
            g.car.Landed += a => { if (a > 0.6f) { g.rig?.Shake(Mathf.Clamp01(a * 0.4f)); Haptics.Pulse(40, 160); } };
            return h;
        }

        // ------------------------------------------------------------------------------ building
        Ctl Button(Transform parent, string id, Sprite bgSprite, Color col, Vector2 anchor, Vector2 pos, Vector2 size, string icon, string label, Action tap, bool overlay = false)
        {
            var img = UIKit.Img(parent, id, bgSprite, col);
            UIKit.Place(img.rectTransform, anchor, pos, size);
            if (icon != null)
            {
                var ic = UIKit.Img(img.transform, "Icon", UIKit.Icon(icon), new Color(1, 1, 1, 0.92f));
                float s = Mathf.Min(size.x, size.y) * (label != null ? 0.42f : 0.58f);
                UIKit.Place(ic.rectTransform, new Vector2(0.5f, 0.5f), new Vector2(0, label != null ? size.y * 0.12f : 0), new Vector2(s, s));
            }
            if (label != null)
            {
                var t = UIKit.Label(img.transform, label, Mathf.RoundToInt(Mathf.Clamp(size.y * 0.2f, 22f, 34f)), TextAnchor.MiddleCenter, new Color(1, 1, 1, 0.95f));
                t.fontStyle = FontStyle.Bold;
                UIKit.Place(t.rectTransform, new Vector2(0.5f, 0.5f), new Vector2(0, icon != null ? -size.y * 0.25f : 0), new Vector2(size.x, 50));
            }
            var c = new Ctl { id = id, rt = img.rectTransform, img = img, baseCol = col, tap = tap, overlay = overlay };
            controls.Add(c);
            return c;
        }

        void Build()
        {
            safe = UIKit.Panel(transform, "Safe");
            ApplySafeArea();
            Sprite R = UIKit.Rounded(), O = UIKit.Circle();
            Color dark = new Color(0.05f, 0.07f, 0.1f, 0.42f);

            var ctlRoot = UIKit.Panel(safe, "Controls");
            UIKit.Stretch(ctlRoot);
            controlsGroup = ctlRoot.gameObject.AddComponent<CanvasGroup>();

            // steering (bottom-left)
            steerL = Button(ctlRoot, "SteerL", O, dark, new Vector2(0, 0), new Vector2(170, 190), new Vector2(250, 250), "left", null, null);
            steerR = Button(ctlRoot, "SteerR", O, dark, new Vector2(0, 0), new Vector2(440, 190), new Vector2(250, 250), "right", null, null);
            steerL.pad = 0.3f; steerR.pad = 0.3f;
            // pedals (bottom-right)
            gas = Button(ctlRoot, "Gas", R, new Color(0.18f, 0.62f, 0.32f, 0.55f), new Vector2(1, 0), new Vector2(-150, 230), new Vector2(210, 340), "arrow", "GAS", null);
            brake = Button(ctlRoot, "Brake", R, new Color(0.72f, 0.2f, 0.18f, 0.5f), new Vector2(1, 0), new Vector2(-390, 170), new Vector2(210, 220), null, "BRAKE", null);
            drift = Button(ctlRoot, "Drift", O, new Color(0.95f, 0.62f, 0.15f, 0.5f), new Vector2(1, 0), new Vector2(-390, 400), new Vector2(170, 170), null, "DRIFT", null);
            gas.pad = 0.2f; brake.pad = 0.2f; drift.pad = 0.1f;

            // top-right buttons
            float bx = -70, by = -70, bs = 104, gap = 120;
            Button(ctlRoot, "Menu", O, dark, new Vector2(1, 1), new Vector2(bx, by), new Vector2(bs, bs), "menu", null, OpenMenu);
            Button(ctlRoot, "Time", O, dark, new Vector2(1, 1), new Vector2(bx - gap, by), new Vector2(bs, bs), "time", null, () => { game.sky.SkipAhead(3f); ShowToast(game.sky.ClockText(), 1.6f); });
            Button(ctlRoot, "Lights", O, dark, new Vector2(1, 1), new Vector2(bx - gap * 2, by), new Vector2(bs, bs), "lights", null, () =>
            {
                car.lightMode = (car.lightMode + 1) % 3;
                ShowToast("Headlights: " + (car.lightMode == 0 ? "Auto" : car.lightMode == 1 ? "On" : "Off"), 1.4f);
            });
            Button(ctlRoot, "Camera", O, dark, new Vector2(1, 1), new Vector2(bx - gap * 3, by), new Vector2(bs, bs), "camera", null, () => { game.rig.NextMode(); ShowToast("Camera: " + CameraRig.ModeNames[game.rig.mode], 1.2f); });
            Button(ctlRoot, "Horn", O, dark, new Vector2(1, 0), new Vector2(-150, 480), new Vector2(110, 110), "horn", null, () => { game.audioSys.Horn(); game.ambient?.Startle(car.transform.position, 70f); });

            clockText = UIKit.Label(ctlRoot, "", 28, TextAnchor.MiddleRight, new Color(1, 1, 1, 0.9f));
            UIKit.Place(clockText.rectTransform, new Vector2(1, 1), new Vector2(-240, -150), new Vector2(420, 40));
            foundText = UIKit.Label(ctlRoot, "", 26, TextAnchor.MiddleRight, new Color(1f, 0.86f, 0.55f, 0.95f));
            UIKit.Place(foundText.rectTransform, new Vector2(1, 1), new Vector2(-240, -188), new Vector2(420, 40));

            // minimap (top-left)
            var mmBg = UIKit.Img(ctlRoot, "MiniBg", O, new Color(0.05f, 0.07f, 0.1f, 0.55f));
            UIKit.Place(mmBg.rectTransform, new Vector2(0, 1), new Vector2(175, -175), new Vector2(300, 300));
            var mask = UIKit.Img(mmBg.transform, "Mask", O, Color.white);
            UIKit.Place(mask.rectTransform, new Vector2(0.5f, 0.5f), Vector2.zero, new Vector2(282, 282));
            mask.gameObject.AddComponent<Mask>().showMaskGraphic = false;
            var mmGo = new GameObject("Map", typeof(RectTransform));
            mmGo.transform.SetParent(mask.transform, false);
            miniMap = mmGo.AddComponent<RawImage>();
            miniMap.texture = game.mapTex;
            miniMap.raycastTarget = false;
            miniMapRt = miniMap.rectTransform;
            UIKit.Place(miniMapRt, new Vector2(0.5f, 0.5f), Vector2.zero, new Vector2(400, 400));
            for (int i = 0; i < 10; i++)
            {
                var pin = UIKit.Img(mask.transform, "Pin", O, new Color(1f, 0.85f, 0.3f));
                UIKit.Place(pin.rectTransform, new Vector2(0.5f, 0.5f), Vector2.zero, new Vector2(26, 26));
                var pt = UIKit.Label(pin.transform, "?", 20, TextAnchor.MiddleCenter, new Color(0.1f, 0.1f, 0.1f));
                pt.fontStyle = FontStyle.Bold;
                UIKit.Place(pt.rectTransform, new Vector2(0.5f, 0.5f), Vector2.zero, new Vector2(26, 26));
                pt.GetComponent<Shadow>().enabled = false;
                miniPins.Add(pin.rectTransform); miniPinText.Add(pt);
            }
            var ring = UIKit.Img(mmBg.transform, "Ring", UIKit.Ring(), new Color(1, 1, 1, 0.65f));
            UIKit.Place(ring.rectTransform, new Vector2(0.5f, 0.5f), Vector2.zero, new Vector2(300, 300));
            var arrow = UIKit.Img(mmBg.transform, "You", UIKit.Icon("arrow"), new Color(1f, 0.45f, 0.2f));
            UIKit.Place(arrow.rectTransform, new Vector2(0.5f, 0.5f), Vector2.zero, new Vector2(34, 34));
            var north = UIKit.Label(mmBg.transform, "N", 30, TextAnchor.MiddleCenter, Color.white);
            north.fontStyle = FontStyle.Bold;
            northRt = north.rectTransform;
            UIKit.Place(northRt, new Vector2(0.5f, 0.5f), new Vector2(0, 140), new Vector2(40, 40));
            Button(ctlRoot, "MapBtn", O, dark, new Vector2(0, 1), new Vector2(345, -300), new Vector2(84, 84), "map", null, OpenMap);
            areaText = UIKit.Label(ctlRoot, "", 28, TextAnchor.MiddleLeft, new Color(1, 1, 1, 0.92f));
            UIKit.Place(areaText.rectTransform, new Vector2(0, 1), new Vector2(255, -355), new Vector2(480, 40));

            // speedometer (bottom-center)
            var spBg = UIKit.Img(ctlRoot, "Speedo", R, new Color(0.05f, 0.07f, 0.1f, 0.45f));
            UIKit.Place(spBg.rectTransform, new Vector2(0.5f, 0), new Vector2(0, 95), new Vector2(300, 150));
            speedText = UIKit.Label(spBg.transform, "0", 84, TextAnchor.MiddleCenter, Color.white);
            speedText.fontStyle = FontStyle.Bold;
            UIKit.Place(speedText.rectTransform, new Vector2(0.5f, 0.5f), new Vector2(-20, 12), new Vector2(220, 100));
            unitText = UIKit.Label(spBg.transform, "MPH", 24, TextAnchor.MiddleLeft, new Color(1, 1, 1, 0.7f));
            UIKit.Place(unitText.rectTransform, new Vector2(0.5f, 0.5f), new Vector2(110, 0), new Vector2(80, 30));
            gearText = UIKit.Label(spBg.transform, "1", 30, TextAnchor.MiddleLeft, new Color(1f, 0.8f, 0.4f));
            gearText.fontStyle = FontStyle.Bold;
            UIKit.Place(gearText.rectTransform, new Vector2(0.5f, 0.5f), new Vector2(110, 36), new Vector2(80, 36));
            var rpmTrack = UIKit.Img(spBg.transform, "RpmTrack", UIKit.Rounded(), new Color(1, 1, 1, 0.12f));
            UIKit.Place(rpmTrack.rectTransform, new Vector2(0.5f, 0.5f), new Vector2(0, -52), new Vector2(240, 12));
            var rb = UIKit.Img(rpmTrack.transform, "Rpm", UIKit.Rounded(), new Color(1f, 0.6f, 0.25f, 0.9f));
            rpmBar = rb.rectTransform;
            rpmBar.anchorMin = new Vector2(0, 0); rpmBar.anchorMax = new Vector2(0, 1); rpmBar.pivot = new Vector2(0, 0.5f); rpmBar.anchoredPosition = Vector2.zero; rpmBar.sizeDelta = new Vector2(0, 0);

            // reset (shows when stuck)
            resetCtl = Button(ctlRoot, "Reset", R, new Color(0.95f, 0.5f, 0.15f, 0.85f), new Vector2(0.5f, 0.5f), new Vector2(0, -60), new Vector2(330, 110), "reset", "FLIP BACK", () => game.RespawnOnRoad());
            resetCtl.rt.gameObject.SetActive(false);

            // toast + discovery banner
            var toastBg = UIKit.Img(safe, "Toast", R, new Color(0.05f, 0.07f, 0.1f, 0.6f));
            UIKit.Place(toastBg.rectTransform, new Vector2(0.5f, 1), new Vector2(0, -70), new Vector2(760, 70));
            toastGroup = toastBg.gameObject.AddComponent<CanvasGroup>();
            toastGroup.alpha = 0f;
            toastText = UIKit.Label(toastBg.transform, "", 30, TextAnchor.MiddleCenter, Color.white);
            UIKit.Stretch(toastText.rectTransform);

            var disc = UIKit.Img(safe, "Discovery", R, new Color(0.08f, 0.1f, 0.14f, 0.82f));
            UIKit.Place(disc.rectTransform, new Vector2(0.5f, 1), new Vector2(0, -190), new Vector2(880, 220));
            discGroup = disc.gameObject.AddComponent<CanvasGroup>();
            discGroup.alpha = 0f;
            var dk = UIKit.Label(disc.transform, "NEW PLACE DISCOVERED", 26, TextAnchor.MiddleCenter, new Color(1f, 0.78f, 0.4f));
            UIKit.Place(dk.rectTransform, new Vector2(0.5f, 1), new Vector2(0, -32), new Vector2(860, 40));
            discTitle = UIKit.Label(disc.transform, "", 60, TextAnchor.MiddleCenter, Color.white);
            discTitle.fontStyle = FontStyle.Bold;
            UIKit.Place(discTitle.rectTransform, new Vector2(0.5f, 1), new Vector2(0, -90), new Vector2(860, 74));
            discBody = UIKit.Label(disc.transform, "", 28, TextAnchor.MiddleCenter, new Color(1, 1, 1, 0.85f));
            UIKit.Place(discBody.rectTransform, new Vector2(0.5f, 1), new Vector2(0, -148), new Vector2(840, 40));
            discCount = UIKit.Label(disc.transform, "", 24, TextAnchor.MiddleCenter, new Color(1f, 0.86f, 0.55f));
            UIKit.Place(discCount.rectTransform, new Vector2(0.5f, 1), new Vector2(0, -190), new Vector2(840, 34));

            BuildMenu();
            BuildMap();
        }

        void ApplySafeArea()
        {
            Rect sa = Screen.safeArea;
            if (Screen.width <= 0 || Screen.height <= 0) { UIKit.Stretch(safe); return; }
            safe.anchorMin = new Vector2(sa.xMin / Screen.width, sa.yMin / Screen.height);
            safe.anchorMax = new Vector2(sa.xMax / Screen.width, sa.yMax / Screen.height);
            safe.offsetMin = Vector2.zero; safe.offsetMax = Vector2.zero;
        }

        Text MenuRow(Transform parent, float y, string label, Action tap)
        {
            var c = Button(parent, label, UIKit.Rounded(), new Color(1, 1, 1, 0.12f), new Vector2(0.5f, 1), new Vector2(0, y), new Vector2(620, 78), null, label, tap, true);
            return c.rt.GetComponentInChildren<Text>();
        }

        void BuildMenu()
        {
            var bg = UIKit.Img(transform, "Menu", UIKit.Rect(), new Color(0.03f, 0.05f, 0.08f, 0.82f));
            menuRoot = bg.rectTransform;
            UIKit.Stretch(menuRoot);
            menuGroup = bg.gameObject.AddComponent<CanvasGroup>();
            var panel = UIKit.Panel(menuRoot, "Panel");
            UIKit.Place(panel, new Vector2(0.5f, 0.5f), Vector2.zero, new Vector2(1400, 1000));
            var title = UIKit.Label(panel, "BACKROADS", 70, TextAnchor.MiddleCenter, new Color(1f, 0.85f, 0.6f));
            title.fontStyle = FontStyle.Bold;
            UIKit.Place(title.rectTransform, new Vector2(0.5f, 1), new Vector2(0, -40), new Vector2(1200, 90));
            var left = UIKit.Panel(panel, "Left"); UIKit.Place(left, new Vector2(0.5f, 1), new Vector2(-340, 0), new Vector2(640, 1000));
            var right = UIKit.Panel(panel, "Right"); UIKit.Place(right, new Vector2(0.5f, 1), new Vector2(340, 0), new Vector2(640, 1000));
            float y = -140, step = 92;
            MenuRow(left, y, "Resume driving", CloseOverlays); y -= step;
            MenuRow(left, y, "Back on the road", () => { CloseOverlays(); game.RespawnOnRoad(); }); y -= step;
            MenuRow(left, y, "Island map & fast travel", () => { CloseOverlays(); OpenMap(); }); y -= step;
            MenuRow(left, y, "Skip to sunset", () => { game.sky.timeOfDay = 18.1f; game.sky.Apply(); }); y -= step;
            MenuRow(left, y, "Skip to night", () => { game.sky.timeOfDay = 22.5f; game.sky.Apply(); }); y -= step;
            MenuRow(left, y, "Skip to morning", () => { game.sky.timeOfDay = 7.2f; game.sky.Apply(); }); y -= step;
            y = -140;
            tiltLabel = MenuRow(right, y, "", () => { Settings.TiltSteer = !Settings.TiltSteer; RefreshMenu(); }); y -= step;
            unitsLabel = MenuRow(right, y, "", () => { Settings.Metric = !Settings.Metric; RefreshMenu(); }); y -= step;
            gfxLabel = MenuRow(right, y, "", () => { Settings.HighQuality = !Settings.HighQuality; Game.ApplyQuality(); RefreshMenu(); }); y -= step;
            dayLabel = MenuRow(right, y, "", () => { Settings.DaySpeed = (Settings.DaySpeed + 1) % 3; RefreshMenu(); }); y -= step;
            soundLabel = MenuRow(right, y, "", () => { Settings.Sound = !Settings.Sound; RefreshMenu(); }); y -= step;
            hapticLabel = MenuRow(right, y, "", () => { Settings.Haptics = !Settings.Haptics; RefreshMenu(); if (Settings.Haptics) Haptics.Pulse(50, 200); }); y -= step;
            var hint = UIKit.Label(panel, "Explore every corner of the island to discover all its places. Tip: hold DRIFT and steer to slide.", 26, TextAnchor.MiddleCenter, new Color(1, 1, 1, 0.6f));
            UIKit.Place(hint.rectTransform, new Vector2(0.5f, 0), new Vector2(0, 90), new Vector2(1300, 60));
            menuRoot.gameObject.SetActive(false);
            RefreshMenu();
        }

        void RefreshMenu()
        {
            tiltLabel.text = "Steering: " + (Settings.TiltSteer ? "Tilt phone" : "Buttons");
            unitsLabel.text = "Units: " + (Settings.Metric ? "km/h" : "mph");
            gfxLabel.text = "Graphics: " + (Settings.HighQuality ? "High" : "Battery saver");
            dayLabel.text = "Day cycle: " + (Settings.DaySpeed == 0 ? "Frozen" : Settings.DaySpeed == 1 ? "Relaxed (18 min)" : "Fast (6 min)");
            soundLabel.text = "Sound: " + (Settings.Sound ? "On" : "Off");
            hapticLabel.text = "Vibration: " + (Settings.Haptics ? "On" : "Off");
            steerL.rt.gameObject.SetActive(!Settings.TiltSteer);
            steerR.rt.gameObject.SetActive(!Settings.TiltSteer);
            steerL.enabled = !Settings.TiltSteer; steerR.enabled = !Settings.TiltSteer;
        }

        void BuildMap()
        {
            var bg = UIKit.Img(transform, "BigMap", UIKit.Rect(), new Color(0.03f, 0.05f, 0.08f, 0.9f));
            mapRoot = bg.rectTransform;
            UIKit.Stretch(mapRoot);
            mapGroup = bg.gameObject.AddComponent<CanvasGroup>();
            var mgo = new GameObject("Map", typeof(RectTransform));
            mgo.transform.SetParent(mapRoot, false);
            bigMap = mgo.AddComponent<RawImage>();
            bigMap.texture = game.mapTex;
            bigMap.raycastTarget = false;
            UIKit.Place(bigMap.rectTransform, new Vector2(0.5f, 0.5f), new Vector2(-120, 0), new Vector2(980, 980));
            foreach (var p in Places.All)
            {
                var pin = UIKit.Img(bigMap.transform, p.name, UIKit.Icon("pin"), Color.white);
                Vector2 uv = MapGen.WorldToUV(new Vector3(p.pos.x, 0, p.pos.y));
                UIKit.Place(pin.rectTransform, new Vector2(uv.x, uv.y), new Vector2(0, 18), new Vector2(44, 44));
                var lbl = UIKit.Label(pin.transform, p.name, 22, TextAnchor.MiddleCenter, Color.white);
                UIKit.Place(lbl.rectTransform, new Vector2(0.5f, 0), new Vector2(0, -16), new Vector2(300, 30));
                var place = p;
                var c = new Ctl { id = "pin " + p.name, rt = pin.rectTransform, img = pin, baseCol = Color.white, overlay = true, pad = 0.4f, noTint = true, tap = () => TravelTap(place) };
                controls.Add(c);
                bigPins.Add(pin.rectTransform);
            }
            var arrow = UIKit.Img(bigMap.transform, "You", UIKit.Icon("arrow"), new Color(1f, 0.45f, 0.2f));
            bigArrow = arrow.rectTransform;
            UIKit.Place(bigArrow, Vector2.zero, Vector2.zero, new Vector2(40, 40));
            var side = UIKit.Label(mapRoot, "", 30, TextAnchor.UpperLeft, Color.white);
            side.name = "MapInfo";
            UIKit.Place(side.rectTransform, new Vector2(0.5f, 0.5f), new Vector2(640, 120), new Vector2(380, 600));
            side.text = "ISLAND MAP\n\nWhite pins: places you have found. Tap one to drive there instantly.\n\nGray pins: still undiscovered. Go find them!";
            Button(mapRoot, "CloseMap", UIKit.Circle(), new Color(1, 1, 1, 0.15f), new Vector2(1, 1), new Vector2(-90, -90), new Vector2(110, 110), "close", null, CloseOverlays, true);
            mapRoot.gameObject.SetActive(false);
        }

        void TravelTap(Place p)
        {
            if (!game.IsFound(p)) { ShowToast("Undiscovered. Drive there to unlock fast travel.", 2f); return; }
            CloseOverlays();
            game.TravelTo(p);
        }

        void OpenMenu() { menuOpen = true; menuRoot.gameObject.SetActive(true); RefreshMenu(); Time.timeScale = 0f; ReleaseAll(); }
        void OpenMap()
        {
            mapOpen = true; mapRoot.gameObject.SetActive(true); Time.timeScale = 0f; ReleaseAll();
            for (int i = 0; i < Places.All.Count; i++)
            {
                bool f = game.IsFound(Places.All[i]);
                bigPins[i].GetComponent<Image>().color = f ? new Color(1f, 0.82f, 0.35f) : new Color(0.55f, 0.58f, 0.62f, 0.8f);
                var t = bigPins[i].GetComponentInChildren<Text>();
                t.text = f ? Places.All[i].name : "?";
            }
        }
        void CloseOverlays() { menuOpen = false; mapOpen = false; menuRoot.gameObject.SetActive(false); mapRoot.gameObject.SetActive(false); Time.timeScale = 1f; ReleaseAll(); }
        void ReleaseAll() { finger.Clear(); foreach (var c in controls) c.held = false; }

        // ------------------------------------------------------------------------------ public API
        public void ShowToast(string msg, float secs) { toastText.text = msg; toastTime = secs; }

        public void ShowDiscovery(Place p, int found, int total)
        {
            discTitle.text = p.name;
            discBody.text = p.blurb;
            discCount.text = found + " / " + total + " places found" + (found == total ? "  —  the whole island!" : "");
            discTime = 5f;
        }

        public void SetResetHint(bool on)
        {
            if (resetCtl.rt.gameObject.activeSelf != on) resetCtl.rt.gameObject.SetActive(on);
        }

        // ------------------------------------------------------------------------------ input
        bool Contains(Ctl c, Vector2 screen)
        {
            if (!c.enabled || !c.rt.gameObject.activeInHierarchy) return false;
            if (!RectTransformUtility.ScreenPointToLocalPointInRectangle(c.rt, screen, null, out Vector2 local)) return false;
            Rect r = c.rt.rect;
            float px = r.width * c.pad, py = r.height * c.pad;
            return local.x >= r.xMin - px && local.x <= r.xMax + px && local.y >= r.yMin - py && local.y <= r.yMax + py;
        }

        Ctl Hit(Vector2 screen)
        {
            bool overlay = menuOpen || mapOpen;
            // later controls are on top
            for (int i = controls.Count - 1; i >= 0; i--)
            {
                var c = controls[i];
                if (c.overlay != overlay) continue;
                if (Contains(c, screen)) return c;
            }
            return null;
        }

        void Press(int id, Vector2 pos)
        {
            var c = Hit(pos);
            finger[id] = c;
            if (c != null)
            {
                c.pulse = 1f;
                if (c.tap != null) { c.tap(); Haptics.Pulse(15, 90); }
            }
        }

        void Drag(int id, Vector2 pos, Vector2 delta)
        {
            if (!finger.TryGetValue(id, out Ctl c)) return;
            if (c == null)
            {
                if (!menuOpen && !mapOpen && game.rig != null) game.rig.Orbit(delta * (1080f / Mathf.Max(1, Screen.height)));
                return;
            }
            // allow sliding a thumb between paired controls
            if (c == steerL || c == steerR)
            {
                if (Contains(steerL, pos)) finger[id] = steerL; else if (Contains(steerR, pos)) finger[id] = steerR;
            }
            else if (c == gas || c == brake)
            {
                if (Contains(gas, pos)) finger[id] = gas; else if (Contains(brake, pos)) finger[id] = brake;
            }
        }

        void Update()
        {
            if (car == null) return;
            float dt = Time.unscaledDeltaTime;
            if (Screen.safeArea.width > 0) ApplySafeArea();

            // gather touches (+ mouse in the editor)
            var seen = new HashSet<int>();
            for (int i = 0; i < Input.touchCount; i++)
            {
                var t = Input.GetTouch(i);
                seen.Add(t.fingerId);
                if (t.phase == TouchPhase.Began) Press(t.fingerId, t.position);
                else if (t.phase == TouchPhase.Moved || t.phase == TouchPhase.Stationary) { if (!finger.ContainsKey(t.fingerId)) Press(t.fingerId, t.position); Drag(t.fingerId, t.position, t.deltaPosition); }
                else finger.Remove(t.fingerId);
            }
            if (Input.touchCount == 0)
            {
                const int mouseId = 999;
                Vector2 mp = Input.mousePosition;
                if (Input.GetMouseButtonDown(0)) Press(mouseId, mp);
                else if (Input.GetMouseButton(0)) Drag(mouseId, mp, mp - lastMouse);
                if (Input.GetMouseButton(0)) seen.Add(mouseId);
                lastMouse = mp;
            }
            var stale = new List<int>();
            foreach (var kv in finger) if (!seen.Contains(kv.Key)) stale.Add(kv.Key);
            foreach (var k in stale) finger.Remove(k);
            foreach (var c in controls) c.held = false;
            foreach (var kv in finger) if (kv.Value != null) kv.Value.held = true;

            // visuals
            foreach (var c in controls)
            {
                c.pulse = Mathf.MoveTowards(c.pulse, 0f, dt * 4f);
                if (c.noTint) continue;
                float k = c.held ? 1f : c.pulse;
                c.img.color = Color.Lerp(c.baseCol, new Color(c.baseCol.r + 0.25f, c.baseCol.g + 0.25f, c.baseCol.b + 0.25f, Mathf.Min(1f, c.baseCol.a + 0.35f)), k);
                c.rt.localScale = Vector3.one * (1f - 0.06f * (c.held ? 1f : 0f));
            }

            if (!menuOpen && !mapOpen) DriveInput(Time.deltaTime);
            else { car.throttleIn = 0; car.brakeIn = 0; car.steerIn = 0; car.handbrakeIn = false; }

            if (Input.GetKeyDown(KeyCode.Escape)) { if (menuOpen || mapOpen) CloseOverlays(); else OpenMenu(); }
            if (Input.GetKeyDown(KeyCode.M)) { if (mapOpen) CloseOverlays(); else OpenMap(); }
            if (!menuOpen && !mapOpen)
            {
                if (Input.GetKeyDown(KeyCode.C)) { game.rig.NextMode(); ShowToast("Camera: " + CameraRig.ModeNames[game.rig.mode], 1.2f); }
                if (Input.GetKeyDown(KeyCode.L)) car.lightMode = (car.lightMode + 1) % 3;
                if (Input.GetKeyDown(KeyCode.H)) game.audioSys.Horn();
                if (Input.GetKeyDown(KeyCode.R)) game.RespawnOnRoad();
                if (Input.GetKeyDown(KeyCode.T)) game.sky.SkipAhead(3f);
            }
            UpdateHud(dt);
        }

        void DriveInput(float dt)
        {
            bool kbGas = Input.GetKey(KeyCode.W) || Input.GetKey(KeyCode.UpArrow);
            bool kbBrake = Input.GetKey(KeyCode.S) || Input.GetKey(KeyCode.DownArrow);
            float kbSteer = (Input.GetKey(KeyCode.D) || Input.GetKey(KeyCode.RightArrow) ? 1f : 0f) - (Input.GetKey(KeyCode.A) || Input.GetKey(KeyCode.LeftArrow) ? 1f : 0f);
            bool wantGas = gas.held || kbGas;
            throttle = Mathf.MoveTowards(throttle, wantGas ? 1f : 0f, dt * (wantGas ? 4f : 8f));
            car.throttleIn = throttle;
            car.brakeIn = brake.held || kbBrake ? 1f : 0f;
            car.handbrakeIn = drift.held || Input.GetKey(KeyCode.Space);
            float steer;
            if (Settings.TiltSteer)
            {
                Vector3 a = Input.acceleration;
                float raw = Screen.orientation == ScreenOrientation.LandscapeRight ? a.y : -a.y;
                steerTilt = Mathf.Lerp(steerTilt, raw, dt * 10f);
                steer = Mathf.Clamp(steerTilt * 2.3f, -1f, 1f);
                if (Mathf.Abs(steer) < 0.05f) steer = 0f;
            }
            else steer = (steerR.held ? 1f : 0f) - (steerL.held ? 1f : 0f);
            if (Mathf.Abs(kbSteer) > 0f) steer = kbSteer;
            car.steerIn = steer;
        }

        void UpdateHud(float dt)
        {
            float spd = Settings.Metric ? car.SpeedKmh : car.SpeedKmh * 0.621371f;
            speedText.text = Mathf.RoundToInt(spd).ToString();
            unitText.text = Settings.Metric ? "KM/H" : "MPH";
            gearText.text = car.Reversing ? "R" : Mathf.Abs(car.Speed) < 0.5f && car.throttleIn < 0.05f ? "N" : car.Gear.ToString();
            rpmBar.sizeDelta = new Vector2(240f * Mathf.Clamp01((car.Rpm - 800f) / 6200f), 0);
            clockText.text = game.sky.ClockText();
            foundText.text = "Places found  " + game.FoundCount + " / " + Places.All.Count;

            areaTimer -= dt;
            if (areaTimer <= 0f) { areaTimer = 0.5f; areaText.text = AreaName(car.transform.position); }

            // minimap
            Vector3 p = car.transform.position;
            Vector2 uv = MapGen.WorldToUV(p);
            float span = MiniSpan / (World.Half * 2f);
            miniMap.uvRect = new Rect(uv.x - span * 0.5f, uv.y - span * 0.5f, span, span);
            float yaw = car.transform.eulerAngles.y;
            miniMapRt.localEulerAngles = new Vector3(0, 0, yaw);
            float r = 128f;
            northRt.anchoredPosition = new Vector2(Mathf.Sin(-yaw * Mathf.Deg2Rad) * r, Mathf.Cos(-yaw * Mathf.Deg2Rad) * r);
            int pi = 0;
            float scale = 400f / MiniSpan;
            foreach (var pl in Places.All)
            {
                if (pi >= miniPins.Count) break;
                Vector2 d = pl.pos - new Vector2(p.x, p.z);
                if (d.magnitude > MiniSpan * 0.5f) continue;
                Vector2 rd = new Vector2(d.x * Mathf.Cos(yaw * Mathf.Deg2Rad) - d.y * Mathf.Sin(yaw * Mathf.Deg2Rad), d.x * Mathf.Sin(yaw * Mathf.Deg2Rad) + d.y * Mathf.Cos(yaw * Mathf.Deg2Rad));
                rd *= scale;
                if (rd.magnitude > 128f) rd = rd.normalized * 128f;
                miniPins[pi].gameObject.SetActive(true);
                miniPins[pi].anchoredPosition = rd;
                bool f = game.IsFound(pl);
                miniPins[pi].GetComponent<Image>().color = f ? new Color(1f, 0.85f, 0.35f) : new Color(1f, 1f, 1f, 0.9f);
                miniPinText[pi].text = f ? "" : "?";
                pi++;
            }
            for (; pi < miniPins.Count; pi++) miniPins[pi].gameObject.SetActive(false);

            if (mapOpen)
            {
                Vector2 u = MapGen.WorldToUV(p);
                bigArrow.anchorMin = u; bigArrow.anchorMax = u;
                bigArrow.anchoredPosition = Vector2.zero;
                bigArrow.localEulerAngles = new Vector3(0, 0, -yaw);
            }

            toastTime -= dt;
            toastGroup.alpha = Mathf.Clamp01(toastTime * 3f);
            discTime -= dt;
            discGroup.alpha = Mathf.Clamp01(Mathf.Min(discTime * 1.5f, (5f - discTime) * 4f));
            controlsGroup.alpha = menuOpen || mapOpen ? 0f : 1f;
        }

        static string AreaName(Vector3 p)
        {
            var t = Tubes.At(p + Vector3.up);
            if (t != null) return t.name;
            foreach (var pl in Places.All)
                if (pl.kind != PlaceKind.Tunnel && pl.kind != PlaceKind.CrystalCave && pl.kind != PlaceKind.IceCave && Vector2.Distance(pl.pos, new Vector2(p.x, p.z)) < pl.radius) return pl.name;
            var w = World.Weights(p.x, p.z);
            if (p.y > World.SnowLine(p.z) || (w.snow > 0.4f && p.z > 320f)) return "Frostpeak Range";
            if (new Vector2(p.x, p.z).magnitude > World.CoastRadius(p.x, p.z) - 80f) return "The Coast";
            float best = w.desert; string name = "Painted Desert";
            if (w.forest > best) { best = w.forest; name = "Whispering Woods"; }
            if (w.meadow > best) { best = w.meadow; name = "Juniper Valley"; }
            if (w.farm > best) { best = w.farm; name = "Golden Fields"; }
            if (w.alpine > best) { best = w.alpine; name = "Pine Hills"; }
            if (w.snow > best) { name = "Frostpeak Foothills"; }
            return name;
        }
    }
}
