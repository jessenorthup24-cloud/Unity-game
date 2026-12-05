// Bakes the procedural island into raw files that tools/build_world.gd turns into Godot resources.
// The generator was written for Unity (left-handed); everything written here is converted to
// Godot's right-handed axes by negating z (positions, normals, directions; quaternions -> (-x,-y,z,w)).
using System;
using System.Collections.Generic;
using System.IO;
using System.Text;
using System.Text.Json;
using UnityEngine;
using Backroads;

static class Bake
{
    static string outDir;
    static BinaryWriter meshW, colW;
    static int meshCount, colCount;
    static readonly HashSet<string> names = new HashSet<string>();

    static Vector3 F(Vector3 v) => new Vector3(v.x, v.y, -v.z);
    static float[] FA(Vector3 v) => new[] { R(v.x), R(v.y), R(-v.z) };
    static float[] QA(Quaternion q) => new[] { -q.x, -q.y, q.z, q.w };
    static float R(float f) => (float)Math.Round(f, 3);

    static int Main(string[] args)
    {
        outDir = args.Length > 0 ? args[0] : ".bake";
        Directory.CreateDirectory(outDir);
        var sw = System.Diagnostics.Stopwatch.StartNew();
        Pack.Load(Path.Combine("packs", "pack.json"));
        World.Generate();
        Console.WriteLine($"world generated {sw.ElapsedMilliseconds} ms");
        if (Array.IndexOf(args, "--diagnose") >= 0) { Diagnose.Run(); return 0; }
        if (Array.IndexOf(args, "--tubes") >= 0) { Diagnose.Tubes(); return 0; }
        if (Array.IndexOf(args, "--counts") >= 0)
        {
            int tr = 0, ro = 0, sm = 0; long nv = 0, fv = 0;
            for (int cj = 0; cj < World.ChunkCount; cj++) for (int ci = 0; ci < World.ChunkCount; ci++)
            { var cd = TerrainMesher.BuildChunk(ci, cj); tr += cd.trees; ro += cd.rocks; sm += cd.small; nv += cd.props.VertexCount; fv += cd.propsFar.VertexCount; }
            Console.WriteLine($"trees {tr} rocks {ro} small {sm} near verts {nv} far verts {fv} chunks {World.ChunkCount * World.ChunkCount}");
            return 0;
        }
        int rayI = Array.IndexOf(args, "--ray");
        if (rayI >= 0)
        {
            var o = new Vector3(float.Parse(args[rayI + 1]), float.Parse(args[rayI + 2]), float.Parse(args[rayI + 3]));
            var d = new Vector3(float.Parse(args[rayI + 4]), float.Parse(args[rayI + 5]), float.Parse(args[rayI + 6])).normalized;
            float prev = float.NaN;
            for (float t = 0; t < 80f; t += 0.05f)
            {
                var q = o + d * t;
                float sh = TerrainMesher.SurfaceHeight(q.x, q.z);
                if (!float.IsNaN(sh) && q.y < sh)
                {
                    Console.WriteLine($"under surface at t={t:0.00} {q} surf {sh:0.00} prev surf {prev:0.00}");
                    TerrainMesher.DebugAt(q.x, q.z);
                    break;
                }
                prev = sh;
            }
            return 0;
        }
        int atI = Array.IndexOf(args, "--at");
        if (atI >= 0)
        {
            for (int a = atI + 1; a + 1 < args.Length; a += 2)
            {
                float x = float.Parse(args[a]), z = float.Parse(args[a + 1]);
                Console.WriteLine($"== at {x} {z}: ground {World.GroundHeight(x, z):0.0} surface {TerrainMesher.SurfaceHeight(x, z):0.0} nat {World.NaturalHeight(x, z):0.0}");
                TerrainMesher.DebugAt(x, z);
                float fx = (x + World.Half) / World.Cell, fz = (z + World.Half) / World.Cell;
                int ci = (int)fx, cj = (int)fz;
                for (int k = 0; k < 2; k++) { int ti = (cj * World.N + ci) * 2 + k; Console.WriteLine($"   k={k} clip {(World.HoleClip.TryGetValue(ti, out float yc) ? yc.ToString("0.0") : "-")}"); }
            }
            return 0;
        }
        if (Array.IndexOf(args, "--floaters") >= 0) { TerrainMesher.DebugFloat = true; for (int cj = 0; cj < World.ChunkCount; cj++) for (int ci = 0; ci < World.ChunkCount; ci++) TerrainMesher.BuildChunk(ci, cj); return 0; }

        meshW = new BinaryWriter(File.Create(Path.Combine(outDir, "meshes.bin")));
        colW = new BinaryWriter(File.Create(Path.Combine(outDir, "cols.bin")));
        meshW.Write(0x4D52424B); colW.Write(0x43524B42);

        var scene = new Dictionary<string, object>();
        var allLights = new List<LightSpot>();

        // structures first: ground clutter in their clearings keeps off their footprints
        Locations.BuildAll();

        // ---------------- terrain chunks
        var chunks = new List<object>();
        for (int cj = 0; cj < World.ChunkCount; cj++)
            for (int ci = 0; ci < World.ChunkCount; ci++)
            {
                var cd = TerrainMesher.BuildChunk(ci, cj);
                string id = ci + "_" + cj;
                var c = new Dictionary<string, object>();
                c["center"] = FA(cd.center);
                c["ground"] = Mesh("ground_" + id, cd.ground);
                var faces = new List<Vector3>();
                for (int k = 0; k < cd.colTris.Count; k++) faces.Add(cd.colVerts[cd.colTris[k]]);
                c["gcol"] = Col("gcol_" + id, faces);
                if (cd.props.VertexCount > 0) c["props"] = Mesh("props_" + id, cd.props);
                if (cd.propsFar.VertexCount > 0) c["far"] = Mesh("far_" + id, cd.propsFar);
                if (cd.propCol.VertexCount > 0) c["pcol"] = Col("pcol_" + id, cd.propCol);
                if (cd.inst.Count > 0) c["inst"] = PackList(cd.inst);
                chunks.Add(c);
            }
        scene["chunks"] = chunks;
        Console.WriteLine($"chunks {sw.ElapsedMilliseconds} ms");

        // ---------------- roads
        var roads = new List<object>();
        int rp = 0;
        foreach (var r in Roads.All)
            foreach (var pc in r.kind == RoadKind.Rail ? RailMesher.Build(r) : RoadMesher.Build(r))
            {
                string id = "road_" + (rp++);
                var o = new Dictionary<string, object>();
                o["name"] = pc.name;
                o["mesh"] = Mesh(id, pc.render);
                if (pc.col.VertexCount > 0) o["col"] = Col(id + "_col", pc.col);
                o["surface"] = r.Surface.ToString();
                o["boxes"] = Boxes(pc.boxes);
                o["lights"] = Lights(pc.lights);
                if (pc.pack.Count > 0) o["pack"] = PackList(pc.pack);
                allLights.AddRange(pc.lights);
                roads.Add(o);
            }
        scene["roads"] = roads;

        // ---------------- tunnels and caves
        var tubes = new List<object>();
        foreach (var t in Tubes.All)
        {
            var st = TubeMesher.Build(t);
            string surf = t.style == TubeStyle.Ice ? "Ice" : t.style == TubeStyle.Road ? "Concrete" : "Rock";
            tubes.Add(StructureObj("tube_" + Slug(t.name), st, surf, false));
            allLights.AddRange(st.lights);
        }
        scene["tubes"] = tubes;

        // ---------------- landmarks
        var structs = new List<object>();
        var allStructs = Locations.BuildAll();
        if (Roads.Rail != null) allStructs.Add(RailMesher.Station(Roads.Rail));
        foreach (var st in allStructs)
        {
            structs.Add(StructureObj("place_" + Slug(st.name), st, st.iceDisk.HasValue ? "Ice" : "Concrete", true));
            allLights.AddRange(st.lights);
        }
        scene["structures"] = structs;

        // ---------------- light halos (one batched mesh)
        scene["halos"] = HaloMesh("halos", allLights);

        // ---------------- clouds
        var clouds = new List<object>();
        var cl = Locations.Clouds(42);
        var crng = new Rng(77);
        for (int i = 0; i < cl.Count; i++)
        {
            var pos = new Vector3(crng.Range(-1100f, 1100f), crng.Range(170f, 260f), crng.Range(-1100f, 1100f));
            float yaw = crng.Range(-20f, 20f);
            clouds.Add(new Dictionary<string, object> { ["mesh"] = Mesh("cloud_" + i, cl[i]), ["pos"] = FA(pos), ["rot"] = QA(Quaternion.Euler(0, yaw, 0)) });
        }
        scene["clouds"] = clouds;

        // ---------------- lakes (water disks)
        var lakes = new List<object>();
        foreach (var L in World.Lakes)
        {
            var o = new Dictionary<string, object> { ["name"] = L.name, ["center"] = new[] { R(L.center.x), R(-L.center.y) }, ["radius"] = L.radius, ["level"] = L.level, ["frozen"] = L.frozen };
            if (!L.frozen) o["mesh"] = Mesh("lake_" + Slug(L.name), Disk(new Vector3(L.center.x, L.level, L.center.y), L.radius + 24f, 28));
            lakes.Add(o);
        }
        scene["lakes"] = lakes;

        // ---------------- the car and the critters
        scene["car"] = CarMeshes.Build();
        scene["critters"] = Critters();

        meshW.Seek(4, SeekOrigin.Begin); // (count is implicit: read until EOF)
        meshW.Close(); colW.Close();
        File.WriteAllText(Path.Combine(outDir, "scene.json"), JsonSerializer.Serialize(scene));
        Console.WriteLine($"meshes {meshCount}, colliders {colCount} ({sw.ElapsedMilliseconds} ms)");

        WriteGameData();
        WriteGrids();
        WriteMap(1024);
        Console.WriteLine($"map {sw.ElapsedMilliseconds} ms");
        Synth.WriteAll(Path.Combine(outDir, "audio"));
        Icons.WriteAll(Path.Combine(outDir, "icons"));
        Console.WriteLine($"done {sw.ElapsedMilliseconds} ms");
        return 0;
    }

    /// <summary>Pack instances grouped by item: [x, y, z, yaw (Godot radians), scale, collide] per instance, Godot space.</summary>
    static Dictionary<string, List<float>> PackList(List<PackInst> list)
    {
        var d = new Dictionary<string, List<float>>();
        foreach (var it in list)
        {
            if (!d.TryGetValue(it.id, out var l)) d[it.id] = l = new List<float>();
            l.Add(R(it.pos.x)); l.Add(R(it.pos.y)); l.Add(R(-it.pos.z));
            l.Add(R(-it.yaw * Mathf.Deg2Rad)); l.Add(R(it.scale)); l.Add(it.collide);
        }
        return d;
    }

    static string Slug(string s)
    {
        var sb = new StringBuilder();
        foreach (char ch in s.ToLowerInvariant()) sb.Append(char.IsLetterOrDigit(ch) ? ch : '_');
        return sb.ToString();
    }

    // ------------------------------------------------------------------ mesh records
    /// <summary>Writes a mesh (triangle soup) and returns its name. Format: name, flags, n, pos[3n], nrm[3n], col[4n], uv[2n], (uv2[2n]).</summary>
    public static string Mesh(string name, MeshBuilder mb, List<Vector2> uv2 = null)
    {
        if (!names.Add(name)) throw new Exception("duplicate mesh " + name);
        int n = mb.tris.Count;
        WriteName(meshW, name);
        meshW.Write(uv2 != null ? 1 : 0);
        meshW.Write(n);
        for (int k = 0; k < n; k++) { var v = mb.verts[mb.tris[k]]; meshW.Write(v.x); meshW.Write(v.y); meshW.Write(-v.z); }
        for (int k = 0; k < n; k++) { var v = mb.norms[mb.tris[k]]; meshW.Write(v.x); meshW.Write(v.y); meshW.Write(-v.z); }
        for (int k = 0; k < n; k++) { var c = mb.cols[mb.tris[k]]; meshW.Write(c.r / 255f); meshW.Write(c.g / 255f); meshW.Write(c.b / 255f); meshW.Write(c.a / 255f); }
        for (int k = 0; k < n; k++) { var u = mb.uvs[mb.tris[k]]; meshW.Write(u.x); meshW.Write(u.y); }
        if (uv2 != null) for (int k = 0; k < n; k++) { var u = uv2[mb.tris[k]]; meshW.Write(u.x); meshW.Write(u.y); }
        meshCount++;
        return name;
    }

    static string Col(string name, MeshBuilder mb)
    {
        var f = new List<Vector3>(mb.tris.Count);
        foreach (int k in mb.tris) f.Add(mb.verts[k]);
        return Col(name, f);
    }

    static string Col(string name, List<Vector3> faces)
    {
        if (!names.Add(name)) throw new Exception("duplicate collider " + name);
        WriteName(colW, name);
        colW.Write(faces.Count);
        foreach (var v in faces) { colW.Write(v.x); colW.Write(v.y); colW.Write(-v.z); }
        colCount++;
        return name;
    }

    static void WriteName(BinaryWriter w, string s)
    {
        var b = Encoding.UTF8.GetBytes(s);
        w.Write(b.Length); w.Write(b);
    }

    static List<object> Boxes(List<ColliderBox> boxes)
    {
        var l = new List<object>();
        foreach (var b in boxes)
        {
            var c = FA(b.center); var q = QA(b.rot);
            l.Add(new[] { c[0], c[1], c[2], R(b.size.x), R(b.size.y), R(b.size.z), q[0], q[1], q[2], q[3] });
        }
        return l;
    }

    static List<object> Lights(List<LightSpot> lights)
    {
        var l = new List<object>();
        foreach (var L in lights)
        {
            if (L.range <= 0f) continue;
            l.Add(new Dictionary<string, object>
            {
                ["pos"] = FA(L.pos), ["color"] = new[] { L.color.r / 255f, L.color.g / 255f, L.color.b / 255f },
                ["range"] = L.range, ["energy"] = L.intensity, ["night"] = L.nightOnly, ["kind"] = L.kind.ToString(), ["phase"] = L.phase
            });
        }
        return l;
    }

    static object StructureObj(string id, Structure st, string surface, bool shadows)
    {
        var o = new Dictionary<string, object>();
        o["name"] = st.name;
        o["mesh"] = Mesh(id, st.mb);
        o["shadows"] = shadows;
        if (st.col.VertexCount > 0) o["col"] = Col(id + "_col", st.col);
        o["surface"] = surface;
        o["boxes"] = Boxes(st.boxes);
        o["lights"] = Lights(st.lights);
        if (st.pack.Count > 0) o["pack"] = PackList(st.pack);
        var parts = new List<object>();
        int pi = 0;
        foreach (var p in st.parts)
        {
            var po = new Dictionary<string, object>
            {
                ["name"] = p.name, ["mesh"] = Mesh(id + "_part" + (pi++), p.mb), ["pivot"] = FA(p.pivot), ["rot"] = QA(p.rot),
                ["axis"] = FA(p.axis), ["speed"] = -p.speed, ["anim"] = p.anim.ToString(), ["glow"] = p.glowMaterial
            };
            if (p.anim == PartAnim.Chairlift)
            {
                po["speed"] = p.speed;
                var path = new List<float>();
                foreach (var v in p.path) path.AddRange(FA(v));
                po["path"] = path;
            }
            parts.Add(po);
        }
        o["parts"] = parts;
        var em = new List<object>();
        foreach (var e in st.emitters) em.Add(new Dictionary<string, object> { ["kind"] = e.kind.ToString(), ["pos"] = FA(e.pos), ["scale"] = e.scale });
        o["emitters"] = em;
        if (st.iceDisk.HasValue) o["ice"] = FA(st.iceDisk.Value);
        return o;
    }

    /// <summary>Camera-facing light halos: vertex = light center, uv = corner, uv2 = (size, mode), normal.x = phase.</summary>
    static string HaloMesh(string name, List<LightSpot> lights)
    {
        var mb = new MeshBuilder();
        var uv2 = new List<Vector2>();
        var corners = new[] { new Vector2(-1, -1), new Vector2(-1, 1), new Vector2(1, 1), new Vector2(1, -1) };
        foreach (var L in lights)
        {
            if (L.haloSize <= 0f) continue;
            float mode = L.kind == LightKind.Blink ? 2f : L.kind == LightKind.Flicker ? 3f : (L.nightOnly ? 0f : 1f);
            int b = mb.verts.Count;
            for (int k = 0; k < 4; k++)
            {
                var col = L.color; col.a = (byte)Mathf.Clamp(Mathf.Round((L.phase - Mathf.Floor(L.phase)) * 255f), 0, 255);
                mb.verts.Add(L.pos); mb.norms.Add(Vector3.up); mb.cols.Add(col); mb.uvs.Add(corners[k]); uv2.Add(new Vector2(L.haloSize, mode));
            }
            mb.tris.Add(b); mb.tris.Add(b + 1); mb.tris.Add(b + 2); mb.tris.Add(b); mb.tris.Add(b + 2); mb.tris.Add(b + 3);
        }
        // phase lives in color alpha (only its fractional part matters to the shader)
        return Mesh(name, mb, uv2);
    }

    static MeshBuilder Disk(Vector3 c, float r, int rings)
    {
        var mb = new MeshBuilder();
        int seg = 48;
        Color32 w = new Color32(255, 255, 255, 255);
        for (int k = 0; k < rings; k++)
            for (int s = 0; s < seg; s++)
            {
                float a0 = s / (float)seg * Mathf.PI * 2f, a1 = (s + 1) / (float)seg * Mathf.PI * 2f;
                float r0 = r * k / rings, r1 = r * (k + 1) / rings;
                Vector3 p00 = c + new Vector3(Mathf.Cos(a0) * r0, 0, Mathf.Sin(a0) * r0), p01 = c + new Vector3(Mathf.Cos(a1) * r0, 0, Mathf.Sin(a1) * r0);
                Vector3 p10 = c + new Vector3(Mathf.Cos(a0) * r1, 0, Mathf.Sin(a0) * r1), p11 = c + new Vector3(Mathf.Cos(a1) * r1, 0, Mathf.Sin(a1) * r1);
                if (k == 0) mb.TriOut(c, p11, p10, c - Vector3.up, w);
                else { mb.TriOut(p00, p11, p10, c - Vector3.up, w); mb.TriOut(p00, p01, p11, c - Vector3.up, w); }
            }
        return mb;
    }

    // ------------------------------------------------------------------ critters
    static object Critters()
    {
        var o = new Dictionary<string, object>();
        var b = new MeshBuilder();
        Props.Octa(b, Vector3.zero, new Vector3(0.12f, 0.1f, 0.32f), MathUtil.C(60, 60, 66));
        o["bird_body"] = Mesh("bird_body", b);
        var w = new MeshBuilder();
        w.Tri(new Vector3(0, 0, 0.12f), new Vector3(0.7f, 0.02f, -0.05f), new Vector3(0, 0, -0.12f), MathUtil.C(70, 70, 76));
        w.Tri(new Vector3(0, 0, 0.12f), new Vector3(0, 0, -0.12f), new Vector3(0.7f, 0.02f, -0.05f), MathUtil.C(60, 60, 66));
        o["bird_wing"] = Mesh("bird_wing", w);
        var wr = new MeshBuilder();
        wr.Tri(new Vector3(0, 0, 0.12f), new Vector3(-0.7f, 0.02f, -0.05f), new Vector3(0, 0, -0.12f), MathUtil.C(70, 70, 76));
        wr.Tri(new Vector3(0, 0, 0.12f), new Vector3(0, 0, -0.12f), new Vector3(-0.7f, 0.02f, -0.05f), MathUtil.C(60, 60, 66));
        o["bird_wing_r"] = Mesh("bird_wing_r", wr);

        Color32 fur = MathUtil.C(150, 104, 66), belly = MathUtil.C(226, 206, 176), dark = MathUtil.C(40, 34, 30);
        var mb = new MeshBuilder();
        mb.Box(new Vector3(0, 1.05f, 0), new Vector3(0.5f, 0.55f, 1.3f), fur, fur, belly);
        mb.Box(new Vector3(0, 1.0f, -0.68f), new Vector3(0.22f, 0.25f, 0.12f), belly, belly, belly);
        o["deer_body"] = Mesh("deer_body", mb);
        for (int v = 0; v < 2; v++)
        {
            var nb = new MeshBuilder();
            nb.BoxRot(new Vector3(0, 0.3f, 0.1f), new Vector3(0.2f, 0.65f, 0.22f), Quaternion.Euler(-25f, 0, 0), fur, true);
            nb.Box(new Vector3(0, 0.62f, 0.32f), new Vector3(0.22f, 0.24f, 0.42f), fur, fur, fur);
            nb.Box(new Vector3(0, 0.62f, 0.55f), new Vector3(0.12f, 0.12f, 0.08f), dark, dark, dark);
            nb.Box(new Vector3(-0.14f, 0.8f, 0.2f), new Vector3(0.18f, 0.06f, 0.06f), fur, fur, fur);
            nb.Box(new Vector3(0.14f, 0.8f, 0.2f), new Vector3(0.18f, 0.06f, 0.06f), fur, fur, fur);
            if (v == 0)
            {
                Color32 antler = MathUtil.C(220, 200, 170);
                nb.Beam(new Vector3(-0.08f, 0.74f, 0.25f), new Vector3(-0.28f, 1.15f, 0.2f), 0.04f, antler);
                nb.Beam(new Vector3(0.08f, 0.74f, 0.25f), new Vector3(0.28f, 1.15f, 0.2f), 0.04f, antler);
                nb.Beam(new Vector3(-0.2f, 0.98f, 0.22f), new Vector3(-0.2f, 1.12f, 0.42f), 0.03f, antler);
                nb.Beam(new Vector3(0.2f, 0.98f, 0.22f), new Vector3(0.2f, 1.12f, 0.42f), 0.03f, antler);
            }
            o["deer_head" + v] = Mesh("deer_head" + v, nb);
        }
        var lm = new MeshBuilder();
        lm.Box(new Vector3(0, -0.4f, 0), new Vector3(0.1f, 0.8f, 0.1f), fur, fur, fur);
        lm.Box(new Vector3(0, -0.78f, 0.02f), new Vector3(0.11f, 0.06f, 0.13f), dark, dark, dark);
        o["deer_leg"] = Mesh("deer_leg", lm);
        var weeds = new List<string>();
        for (int i = 0; i < 7; i++)
        {
            var tw = new MeshBuilder();
            Props.Tumbleweed(tw, new Vector3(0, -0.45f, 0), 1f, new Rng(500 + i));
            weeds.Add(Mesh("weed_" + i, tw));
        }
        o["weeds"] = weeds;
        return o;
    }

    // ------------------------------------------------------------------ gameplay data
    static void WriteGameData()
    {
        var d = new Dictionary<string, object>();
        d["half"] = World.Half; d["cell"] = World.Cell; d["n"] = World.N; d["sea"] = World.SeaLevel;
        var places = new List<object>();
        foreach (var p in Places.All)
            places.Add(new Dictionary<string, object>
            {
                ["name"] = p.name, ["blurb"] = p.blurb, ["kind"] = p.kind.ToString(), ["x"] = R(p.pos.x), ["z"] = R(-p.pos.y),
                ["radius"] = p.radius, ["ground"] = R(World.GroundHeight(p.pos.x, p.pos.y))
            });
        d["places"] = places;
        var roads = new List<object>();
        foreach (var r in Roads.All)
        {
            if (r.kind == RoadKind.Rail) continue;
            var pts = new List<float>();
            for (int i = 0; i < r.p.Count; i++)
            {
                pts.Add(R(r.p[i].x)); pts.Add(R(r.p[i].y)); pts.Add(R(-r.p[i].z));
                pts.Add(R(r.dir[i].x)); pts.Add(R(-r.dir[i].y)); pts.Add((int)r.span[i]);
            }
            roads.Add(new Dictionary<string, object> { ["name"] = r.name, ["kind"] = r.kind.ToString(), ["half_width"] = r.halfWidth, ["surface"] = r.Surface.ToString(), ["pts"] = pts });
        }
        d["roads"] = roads;
        if (Roads.Rail != null)
        {
            // the train runs on the rail tops: x, y, z per sample (Godot space), closed loop
            var rp = new List<float>();
            foreach (var v in Roads.Rail.p) { rp.Add(R(v.x)); rp.Add(R(v.y + RailMesher.RailTop)); rp.Add(R(-v.z)); }
            d["rail"] = new Dictionary<string, object> { ["pts"] = rp, ["station"] = RailMesher.StationIndex, ["loop"] = true };
        }
        var tubes = new List<object>();
        foreach (var t in Tubes.All)
        {
            var path = new List<float>();
            foreach (var v in t.path) path.AddRange(FA(v));
            tubes.Add(new Dictionary<string, object>
            {
                ["name"] = t.name, ["style"] = t.style.ToString(), ["open_start"] = t.openStart, ["open_end"] = t.openEnd, ["shell"] = t.shell,
                ["path"] = path, ["half_w"] = t.halfW, ["ceil"] = t.ceil, ["along"] = t.along, ["length"] = t.length,
                ["min"] = new[] { t.min.x, -t.max.y }, ["max"] = new[] { t.max.x, -t.min.y }
            });
        }
        d["tubes"] = tubes;
        var lakes = new List<object>();
        foreach (var L in World.Lakes) lakes.Add(new Dictionary<string, object> { ["name"] = L.name, ["x"] = L.center.x, ["z"] = -L.center.y, ["radius"] = L.radius, ["level"] = L.level, ["frozen"] = L.frozen });
        d["lakes"] = lakes;
        // spawn: the Valley Road, like the Unity version
        File.WriteAllText(Path.Combine(outDir, "gamedata.json"), JsonSerializer.Serialize(d));
    }

    /// <summary>Per grid vertex (Godot orientation: row j covers z = -Half + j*Cell): heights, biome weights, road distance, coast.</summary>
    static void WriteGrids()
    {
        int V = World.N + 1;
        using (var w = new BinaryWriter(File.Create(Path.Combine(outDir, "grids.bin"))))
        {
            w.Write(V);
            var h = new float[V * V]; var rd = new float[V * V]; var coast = new float[V * V];
            var wts = new byte[V * V * 8];
            for (int j = 0; j < V; j++)
                for (int i = 0; i < V; i++)
                {
                    float x = -World.Half + i * World.Cell, zg = -World.Half + j * World.Cell, zu = -zg;
                    int k = j * V + i;
                    h[k] = World.GroundHeight(x, zu);
                    rd[k] = Roads.RoadDistAt(x, zu);
                    coast[k] = World.CoastRadius(x, zu) - Mathf.Sqrt(x * x + zu * zu);
                    var bw = World.Weights(x, zu);
                    wts[k * 8 + 0] = B(bw.desert); wts[k * 8 + 1] = B(bw.meadow); wts[k * 8 + 2] = B(bw.farm);
                    wts[k * 8 + 3] = B(bw.forest); wts[k * 8 + 4] = B(bw.alpine); wts[k * 8 + 5] = B(bw.snow);
                    wts[k * 8 + 6] = B(World.GroundNormal(x, zu).y); wts[k * 8 + 7] = 0;
                }
            foreach (var f in h) w.Write(f);
            foreach (var f in rd) w.Write(f);
            foreach (var f in coast) w.Write(f);
            w.Write(wts);
        }
    }

    static byte B(float f) => (byte)Mathf.Clamp(Mathf.Round(f * 255f), 0, 255);

    static void WriteMap(int size)
    {
        var px = MapGen.Paint(size);
        using (var w = new BinaryWriter(File.Create(Path.Combine(outDir, "map.rgb"))))
        {
            w.Write(size);
            // image row 0 = north (+z in Unity = -z in Godot)
            for (int row = 0; row < size; row++)
            {
                int y = size - 1 - row;
                for (int x = 0; x < size; x++) { var c = px[y * size + x]; w.Write(c.r); w.Write(c.g); w.Write(c.b); }
            }
        }
    }
}
