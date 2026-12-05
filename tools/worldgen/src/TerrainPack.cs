using UnityEngine;

namespace Backroads
{
    /// <summary>
    /// Ground cover from the handcrafted pack: the same biome rules as the procedural props, but
    /// every tree, bush, rock and tuft is a pack item. Near detail is the item itself (instanced in
    /// Godot); far LOD and the trunk/rock colliders still come from the simple procedural shapes.
    /// </summary>
    public static partial class TerrainMesher
    {
        static readonly string[] OakIds = { "oak_a", "oak_b", "oak_c", "oak_d", "oak_e", "poplar" };
        static readonly string[] FallIds = { "fall_a", "fall_b", "fall_c", "fall_pine_a", "fall_pine_b" };
        static readonly string[] PineIds = { "pine_a", "pine_b", "pine_c", "pine_d", "pine_e" };
        static readonly string[] SnowPineIds = { "snow_pine_a", "snow_pine_b", "snow_pine_c", "snow_pine_d", "snow_pine_e" };
        static readonly string[] SnowOakIds = { "snow_oak_a", "snow_oak_b", "snow_oak_c" };
        static readonly string[] DeadIds = { "dead_a", "dead_b", "dead_c" };
        static readonly string[] GrassIds = { "grass_a", "grass_b", "grass_c", "grass_d", "grass_e" };
        static readonly string[] FallGrassIds = { "fall_grass_a", "fall_grass_b", "fall_grass_c" };
        static readonly string[] SnowGrassIds = { "snow_grass_a", "snow_grass_b" };
        static readonly string[] BushIds = { "bush_a", "bush_b", "bush_c" };
        static readonly string[] RockIds = { "rock_gray_a", "rock_gray_b", "rock_brown_a", "rock_brown_b" };
        static readonly string[] SandRockIds = { "sand_rock_a", "sand_rock_b", "sand_rock_c", "sand_rock_d", "sand_rock_e", "sand_rock_f", "sand_rock_g", "sand_slab" };
        static readonly string[] SnowRockIds = { "snow_rock_a", "snow_rock_b", "snow_rock_c", "snow_rock_d" };
        static readonly string[] PebbleIds = { "pebble_a", "pebble_b", "pebble_c" };
        static readonly string[] CactusIds = { "cactus_a", "cactus_b", "cactus_c", "cactus_e", "cactus_a", "cactus_c" };
        static readonly string[] PalmIds = { "palm_a", "palm_b", "palm_c", "palm_d", "palm_tall" };

        static string Pk(Rng rng, string[] ids) { return ids[Mathf.Min(ids.Length - 1, (int)(rng.Value() * ids.Length))]; }

        static void Put(ChunkData cd, string id, Vector3 p, float s, Rng rng, float sink = 0.06f)
        {
            cd.inst.Add(new PackInst { id = id, pos = p - new Vector3(0, sink * s, 0), yaw = rng.Value() * 360f, scale = s, collide = Pack.AutoCollide(id, 0) });
        }

        /// <summary>A pack tree with a matching far-LOD stand-in and trunk collider.</summary>
        static void Tree(ChunkData cd, string id, Vector3 p, float s, Rng rng, int proxy, bool snowy = false, bool autumn = false)
        {
            Put(cd, id, p, s, rng, 0.1f);
            float h = Pack.Size(id).y * s;
            float ps = h / 6.5f;
            switch (proxy)
            {
                case 0: Props.Oak(null, cd.propsFar, cd.propCol, p, ps, rng, autumn); break;
                case 1: Props.Pine(null, cd.propsFar, cd.propCol, p, ps, rng, snowy); break;
                case 2: Props.Birch(null, cd.propsFar, cd.propCol, p, ps, rng); break;
                case 3: Props.Saguaro(null, cd.propsFar, cd.propCol, p, Mathf.Max(0.5f, h / 4.5f), rng); break;
                default: Props.TrunkCollider(cd.propCol, p, 0.55f * s, Mathf.Min(h, 4f)); break;
            }
            cd.trees++;
        }

        /// <summary>A pack rock. Its own mesh is the collider: boulders too heavy to shift (over ~30 t) are
        /// fixed exact colliders, anything smaller is a loose rigid body that a car can shove, roll or
        /// get wrecked by. Big ones keep a procedural far stand-in.</summary>
        static void PackRock(ChunkData cd, string id, Vector3 p, float s, Rng rng, Color32 c)
        {
            var sz = Pack.Size(id) * s;
            float tonnes = sz.x * sz.y * sz.z * 0.42f * 2.6f;
            cd.inst.Add(new PackInst { id = id, pos = p - new Vector3(0, 0.12f * s, 0), yaw = rng.Value() * 360f, scale = s, collide = tonnes > 30f ? 2 : 3 });
            if (sz.x > 1.8f) Props.Rock(null, cd.propsFar, null, p, new Vector3(sz.x * 0.8f, sz.y * 1.1f, sz.z * 0.8f), rng, c, false);
            cd.rocks++;
        }

        static void PlacePack(ChunkData cd, Vector3 p, Vector3 n, BiomeWeights w, float roll, float pick, Rng rng, bool treeOk, bool snowy, bool beach, float h, float x, float z)
        {
            // steep ground: rocks only
            if (n.y < 0.72f)
            {
                if (roll < 0.07f)
                {
                    float s = 0.7f + pick * 0.9f;
                    if (w.desert > 0.4f) PackRock(cd, Pk(rng, SandRockIds), p, s, rng, MathUtil.C(178, 102, 70));
                    else if (snowy) PackRock(cd, Pk(rng, SnowRockIds), p, s * 1.3f, rng, MathUtil.C(128, 124, 120));
                    else PackRock(cd, Pk(rng, RockIds), p, s, rng, MathUtil.C(128, 124, 120));
                }
                return;
            }

            if (beach)
            {
                bool tropical = z < 150f && !snowy;
                if (tropical && treeOk && roll < 0.018f) { Tree(cd, Pk(rng, PalmIds), p, 0.85f + rng.Value() * 0.35f, rng, 4); }
                else if (roll < 0.025f) { Put(cd, Pk(rng, new[] { "log_a", "log_b", "log_c" }), p, 0.9f + pick * 0.6f, rng); cd.small++; }
                else if (roll < 0.04f) { PackRock(cd, Pk(rng, tropical ? PebbleIds : RockIds), p, 0.6f + pick * 0.6f, rng, MathUtil.C(150, 146, 138)); }
                else if (roll < 0.08f && h > 1.6f) { Put(cd, Pk(rng, tropical ? new[] { "grass_c", "grass_d" } : SnowGrassIds), p, 0.9f + rng.Value() * 0.4f, rng); cd.small++; }
                return;
            }

            float r = pick;
            if ((r -= w.desert) < 0f) { DesertPack(cd, p, roll, rng, treeOk); return; }
            if (snowy) { SnowPack(cd, p, roll, rng, treeOk, h); return; }
            if ((r -= w.forest) < 0f) { ForestPack(cd, p, roll, rng, treeOk, x, z); return; }
            if ((r -= w.alpine) < 0f) { AlpinePack(cd, p, roll, rng, treeOk); return; }
            if ((r -= w.snow) < 0f) { AlpinePack(cd, p, roll, rng, treeOk); return; }
            if ((r -= w.farm) < 0f) { FarmPack(cd, p, roll, rng, treeOk); return; }
            MeadowPack(cd, p, roll, rng, treeOk);
        }

        static void ForestPack(ChunkData cd, Vector3 p, float roll, Rng rng, bool treeOk, float x, float z)
        {
            float dens = 0.27f + 0.15f * Noise.Fbm(x / 90f + 20f, z / 90f, 2);
            bool autumnZone = Noise.Fbm(x / 140f - 7f, z / 140f + 3f, 2) > 0.28f;
            if (treeOk && roll < dens)
            {
                float t = rng.Value(), s = 0.85f + rng.Value() * 0.45f;
                if (autumnZone && rng.Chance(0.6f)) { string id = Pk(rng, FallIds); Tree(cd, id, p, s, rng, id.Contains("pine") ? 1 : 0, false, true); }
                else if (t < 0.5f) Tree(cd, Pk(rng, OakIds), p, s, rng, 0);
                else if (t < 0.85f) Tree(cd, Pk(rng, PineIds), p, s * 1.1f, rng, 1);
                else Tree(cd, "birch", p, s, rng, 2);
                return;
            }
            roll = (roll - dens) / (1f - dens);
            if (roll < 0.08f) { Put(cd, autumnZone ? "fall_bush" : Pk(rng, BushIds), p, 0.9f + rng.Value() * 0.6f, rng); cd.small++; }
            else if (roll < 0.10f) { PackRock(cd, Pk(rng, RockIds), p, 0.5f + rng.Value() * 0.5f, rng, MathUtil.C(124, 124, 118)); }
            else if (roll < 0.13f) { Put(cd, rng.Chance(0.5f) ? "mushroom_a" : "mushroom_b", p, 0.9f + rng.Value() * 0.6f, rng); cd.small++; }
            else if (roll < 0.15f) { Put(cd, Pk(rng, new[] { "log_a", "log_c", "stump_a", "stump_b" }), p, 0.9f + rng.Value() * 0.5f, rng); cd.small++; }
            else if (roll < 0.17f && rng.Chance(0.5f)) { Tree(cd, Pk(rng, DeadIds), p, 0.8f + rng.Value() * 0.3f, rng, 4); }
            else if (roll < 0.29f) { Put(cd, autumnZone ? Pk(rng, FallGrassIds) : Pk(rng, GrassIds), p, 0.9f + rng.Value() * 0.6f, rng); cd.small++; }
        }

        static void MeadowPack(ChunkData cd, Vector3 p, float roll, Rng rng, bool treeOk)
        {
            if (treeOk && roll < 0.03f) { Tree(cd, Pk(rng, OakIds), p, 1f + rng.Value() * 0.35f, rng, 0); }
            else if (roll < 0.055f) { Put(cd, Pk(rng, BushIds), p, 1f + rng.Value() * 0.5f, rng); cd.small++; }
            else if (roll < 0.068f) { PackRock(cd, Pk(rng, RockIds), p, 0.5f + rng.Value() * 0.5f, rng, MathUtil.C(140, 136, 128)); }
            else if (roll < 0.09f) { Put(cd, rng.Chance(0.7f) ? "flowers_red" : "sunflower", p, 0.9f + rng.Value() * 0.4f, rng); cd.small++; }
            else if (roll < 0.30f) { Put(cd, Pk(rng, GrassIds), p, 0.9f + rng.Value() * 0.7f, rng); cd.small++; }
        }

        /// <summary>Small ground cover inside a place's clearing (kept off buildings and props).</summary>
        static void ClearingClutter(ChunkData cd, Vector3 p, float roll, Rng rng, float x, float z, float h)
        {
            if (World.GroundNormal(x, z).y < 0.8f) return;
            var w = World.Weights(x, z);
            bool snowy = h > World.SnowLine(z) - 8f || w.snow * MathUtil.Smoothstep(300f, 380f, z) > 0.45f;
            if (snowy) { if (roll < 0.06f) { Put(cd, Pk(rng, SnowGrassIds), p, 0.8f + rng.Value() * 0.4f, rng); cd.small++; } return; }
            if (w.desert > 0.5f)
            {
                if (roll < 0.05f) { Put(cd, rng.Chance(0.5f) ? "desert_shrub" : "desert_shrub_b", p, 0.5f + rng.Value() * 0.4f, rng); cd.small++; }
                else if (roll < 0.09f) { Put(cd, Pk(rng, FallGrassIds), p, 0.5f + rng.Value() * 0.4f, rng); cd.small++; }
                return;
            }
            if (roll < 0.012f) { Put(cd, Pk(rng, BushIds), p, 0.8f + rng.Value() * 0.4f, rng); cd.small++; }
            else if (roll < 0.03f) { Put(cd, "flowers_red", p, 0.8f + rng.Value() * 0.3f, rng); cd.small++; }
            else { Put(cd, Pk(rng, GrassIds), p, 0.7f + rng.Value() * 0.5f, rng); cd.small++; }
        }

        static void FarmPack(ChunkData cd, Vector3 p, float roll, Rng rng, bool treeOk)
        {
            if (treeOk && roll < 0.012f) { Tree(cd, rng.Chance(0.6f) ? "apple" : Pk(rng, OakIds), p, 1f + rng.Value() * 0.3f, rng, 0); }
            else if (roll < 0.016f && treeOk) { Put(cd, rng.Chance(0.6f) ? "hay_roll" : "hay_stack", p, 1f, rng, 0.02f); cd.small++; }
            else if (roll < 0.05f) { Put(cd, Pk(rng, GrassIds), p, 0.9f + rng.Value() * 0.4f, rng); cd.small++; }
            else if (roll < 0.06f) { Put(cd, "sunflower", p, 0.9f + rng.Value() * 0.3f, rng); cd.small++; }
        }

        static void AlpinePack(ChunkData cd, Vector3 p, float roll, Rng rng, bool treeOk)
        {
            if (treeOk && roll < 0.2f) { Tree(cd, Pk(rng, PineIds), p, 0.9f + rng.Value() * 0.5f, rng, 1); }
            else if (roll < 0.33f) { PackRock(cd, Pk(rng, RockIds), p, 0.6f + rng.Value() * 0.9f, rng, MathUtil.C(132, 128, 122)); }
            else if (roll < 0.38f) { Put(cd, Pk(rng, BushIds), p, 0.8f + rng.Value() * 0.4f, rng); cd.small++; }
            else if (roll < 0.50f) { Put(cd, Pk(rng, GrassIds), p, 0.9f + rng.Value() * 0.5f, rng); cd.small++; }
            else if (roll < 0.51f) { Put(cd, "flowers_red", p, 0.8f, rng); cd.small++; }
        }

        static void SnowPack(ChunkData cd, Vector3 p, float roll, Rng rng, bool treeOk, float h)
        {
            bool aboveTrees = h > 150f;
            if (treeOk && !aboveTrees && roll < 0.2f)
            {
                if (rng.Chance(0.8f)) Tree(cd, Pk(rng, SnowPineIds), p, 0.9f + rng.Value() * 0.5f, rng, 1, true);
                else Tree(cd, Pk(rng, SnowOakIds), p, 0.9f + rng.Value() * 0.3f, rng, 0);
            }
            else if (roll < 0.30f) { PackRock(cd, Pk(rng, SnowRockIds), p, 0.8f + rng.Value() * 1.2f, rng, MathUtil.C(118, 120, 128)); }
            else if (!aboveTrees && roll < 0.315f) { Tree(cd, Pk(rng, DeadIds), p, 0.8f + rng.Value() * 0.3f, rng, 4); }
            else if (roll < 0.33f) { Put(cd, "snow_bush", p, 0.9f + rng.Value() * 0.4f, rng); cd.small++; }
            else if (roll < 0.36f) { Put(cd, Pk(rng, SnowGrassIds), p, 0.9f + rng.Value() * 0.4f, rng); cd.small++; }
            else if (roll < 0.3604f && treeOk) { Put(cd, "snowman", p, 1f, rng, 0.02f); cd.small++; }
        }

        static void DesertPack(ChunkData cd, Vector3 p, float roll, Rng rng, bool treeOk)
        {
            if (treeOk && roll < 0.03f) { Tree(cd, Pk(rng, CactusIds), p, 0.9f + rng.Value() * 0.6f, rng, 3); }
            else if (roll < 0.05f) { Put(cd, "cactus_d", p, 0.8f + rng.Value() * 0.5f, rng); cd.small++; }
            else if (roll < 0.062f) { Put(cd, "agave", p, 0.6f + rng.Value() * 0.5f, rng); cd.small++; }
            else if (roll < 0.12f) { Put(cd, rng.Chance(0.5f) ? "desert_shrub" : "desert_shrub_b", p, 0.6f + rng.Value() * 0.5f, rng); cd.small++; }
            else if (roll < 0.15f) { PackRock(cd, Pk(rng, SandRockIds), p, 0.4f + rng.Value() * 0.6f, rng, MathUtil.C(186, 112, 76)); }
            else if (roll < 0.16f) { PackRock(cd, Pk(rng, PebbleIds), p, 0.8f + rng.Value() * 0.6f, rng, MathUtil.C(186, 112, 76)); }
            else if (treeOk && roll < 0.165f) { Tree(cd, rng.Chance(0.5f) ? "desert_dead" : Pk(rng, DeadIds), p, 0.6f + rng.Value() * 0.3f, rng, 4); }
            else if (roll < 0.175f) { Put(cd, "tumbleweed", p, 0.8f + rng.Value() * 0.5f, rng, 0.15f); cd.small++; }
            else if (roll < 0.20f) { Put(cd, Pk(rng, FallGrassIds), p, 0.6f + rng.Value() * 0.4f, rng); cd.small++; }
        }
    }
}
