using System;
using System.Collections.Generic;
using System.IO;
using System.Text.Json;
using UnityEngine;

namespace Backroads
{
    /// <summary>One placed item of the handcrafted low-poly pack (Unity world coords, bottom center).</summary>
    public struct PackInst
    {
        public string id;
        public Vector3 pos;
        public float yaw;      // Unity yaw in degrees of the item's own frame (its front is local -Z)
        public float scale;
        public int collide;    // 0 none, 1 box (baked), 2 exact mesh collider (built in Godot), 3 loose physics object
    }

    /// <summary>
    /// Catalog of the pack items the island uses (packs/pack.json, written by
    /// tools/blender/export_pack.py). Only sizes and kinds are needed here; the meshes go straight to
    /// Godot. Without the private assets the catalog is empty and the world falls back to the
    /// procedural props.
    /// </summary>
    public static class Pack
    {
        public class Item { public string kind; public Vector3 size; public float trunk; public int tris; }
        public static readonly Dictionary<string, Item> Items = new Dictionary<string, Item>();
        public static bool Available { get { return Items.Count > 0; } }

        public static void Load(string path)
        {
            Items.Clear();
            if (!File.Exists(path)) { Console.WriteLine("pack catalog not found (" + path + "): procedural props only"); return; }
            using var doc = JsonDocument.Parse(File.ReadAllText(path));
            foreach (var e in doc.RootElement.EnumerateObject())
            {
                var s = e.Value.GetProperty("size");
                Items[e.Name] = new Item
                {
                    kind = e.Value.GetProperty("kind").GetString(),
                    // catalog sizes are Godot axes; Unity's only differ in the sign of z
                    size = new Vector3((float)s[0].GetDouble(), (float)s[1].GetDouble(), (float)s[2].GetDouble()),
                    trunk = (float)e.Value.GetProperty("trunk").GetDouble(),
                    tris = e.Value.GetProperty("tris").GetInt32(),
                };
            }
            Console.WriteLine($"pack catalog: {Items.Count} items");
        }

        public static bool Has(string id) { return Items.ContainsKey(id); }
        public static Vector3 Size(string id) { return Items.TryGetValue(id, out var it) ? it.size : new Vector3(2, 2, 2); }

        /// <summary>Item yaw for a structure-style yaw (local +z is the front, as Locations uses).</summary>
        public static float FromFrontYaw(float yawFrontZ) { return yawFrontZ + 180f; }

        public static PackInst Make(string id, Vector3 pos, float yawFrontZ, float scale = 1f, int collide = 0)
        {
            return new PackInst { id = id, pos = pos, yaw = FromFrontYaw(yawFrontZ), scale = scale, collide = collide };
        }

        /// <summary>Box collider for an instance (footprint and height from the catalog).</summary>
        public static ColliderBox Box(PackInst p, float shrink = 0.9f)
        {
            var s = Size(p.id) * p.scale;
            var q = Quaternion.Euler(0, p.yaw, 0);
            return new ColliderBox(p.pos + new Vector3(0, s.y * 0.5f, 0), new Vector3(s.x * shrink, s.y, s.z * shrink), q);
        }

        /// <summary>Movable props: frozen in place until something touches them, then real rigid bodies
        /// with a fitting mass (Godot LooseProps). Rocks decide by size in TerrainMesher.PackRock.</summary>
        public static readonly HashSet<string> LooseIds = new HashSet<string> {
            "barrel", "bucket", "beach_ball", "camp_chair", "deck_chair", "hay_roll", "hay_stack", "lantern",
            "lifebuoy", "sled", "slalom_flag", "surfboard_a", "surfboard_b", "wagon_wheel", "wheelbarrow",
            "wood_pile", "signpost", "scarecrow", "snowman", "fence_rail", "picket_fence", "picket_gate",
            "canoe", "sleeping_bag", "umbrella_a", "umbrella_b", "log_a", "log_b", "log_c", "log_bench",
            "hitching_post", "cart_blue", "cart_red", "cart_popcorn",
        };
        /// <summary>Small fixed things you can still hit: exact static colliders.</summary>
        public static readonly HashSet<string> SolidIds = new HashSet<string> { "stump_a", "stump_b", "snow_stump", "log_pile", "firepit", "campfire", "snow_bush" };

        public static int AutoCollide(string id, int collide)
        {
            if (LooseIds.Contains(id)) return 3;
            if (SolidIds.Contains(id)) return 2;
            return collide;
        }

        public static string Pick(Rng rng, params string[] ids) { return ids[Mathf.Min(ids.Length - 1, (int)(rng.Value() * ids.Length))]; }
    }
}
