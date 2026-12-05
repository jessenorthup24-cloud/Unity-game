using System.Collections.Generic;
using UnityEngine;

namespace Backroads
{
    /// <summary>Chunk output: render mesh for the ground, a welded collider mesh, and prop meshes.</summary>
    public class ChunkData
    {
        public int ci, cj;
        public Vector3 center;
        public MeshBuilder ground = new MeshBuilder();
        public List<Vector3> colVerts = new List<Vector3>();
        public List<int> colTris = new List<int>();
        public MeshBuilder props = new MeshBuilder();     // near detail
        public MeshBuilder propsFar = new MeshBuilder();  // far LOD
        public MeshBuilder propCol = new MeshBuilder();   // trunks & rocks for physics
        public int trees, rocks, small;
    }

    public static class TerrainMesher
    {
        public static ChunkData BuildChunk(int ci, int cj)
        {
            var cd = new ChunkData { ci = ci, cj = cj };
            int i0 = ci * World.ChunkCells, j0 = cj * World.ChunkCells;
            cd.center = new Vector3(World.GX(i0) + World.ChunkCells * World.Cell * 0.5f, 0f, World.GZ(j0) + World.ChunkCells * World.Cell * 0.5f);
            var tri = new Vector3[3];
            // collider: welded grid
            int n = World.ChunkCells + 1;
            for (int j = 0; j < n; j++)
                for (int i = 0; i < n; i++)
                    cd.colVerts.Add(World.GP(i0 + i, j0 + j));
            float hsum = 0f;
            for (int j = j0; j < j0 + World.ChunkCells; j++)
                for (int i = i0; i < i0 + World.ChunkCells; i++)
                {
                    for (int k = 0; k < 2; k++)
                    {
                        if (World.Hole[(j * World.N + i) * 2 + k]) continue;
                        World.TriangleVerts(i, j, k, tri);
                        Vector3 c = (tri[0] + tri[1] + tri[2]) / 3f;
                        Vector3 nrm = Vector3.Cross(tri[1] - tri[0], tri[2] - tri[0]).normalized;
                        float rnd = Noise.Hash(i * 2 + k, j, 11);
                        Color32 col = World.TerrainColor(c.x, c.z, c.y, nrm.y, rnd);
                        cd.ground.TriW(tri[0], tri[1], tri[2], col);
                        hsum += c.y;
                        // collider triangle indices (local grid)
                        cd.colTris.Add(LocalIndex(tri[0], i0, j0, n));
                        cd.colTris.Add(LocalIndex(tri[1], i0, j0, n));
                        cd.colTris.Add(LocalIndex(tri[2], i0, j0, n));
                    }
                }
            cd.center.y = hsum / Mathf.Max(1, cd.ground.VertexCount / 3);
            Scatter(cd);
            return cd;
        }

        static int LocalIndex(Vector3 p, int i0, int j0, int n)
        {
            int i = Mathf.RoundToInt((p.x + World.Half) / World.Cell) - i0;
            int j = Mathf.RoundToInt((p.z + World.Half) / World.Cell) - j0;
            return j * n + i;
        }

        // ------------------------------------------------------------------------------------------
        static readonly Color32[] FlowerCols = { MathUtil.C(250, 220, 70), MathUtil.C(240, 240, 250), MathUtil.C(220, 90, 150), MathUtil.C(150, 110, 230), MathUtil.C(250, 140, 60) };

        static void Scatter(ChunkData cd)
        {
            float step = 4.6f;
            float x0 = World.GX(cd.ci * World.ChunkCells), z0 = World.GZ(cd.cj * World.ChunkCells);
            float size = World.ChunkCells * World.Cell;
            int cells = Mathf.FloorToInt(size / step);
            for (int gj = 0; gj < cells; gj++)
                for (int gi = 0; gi < cells; gi++)
                {
                    int hx = cd.ci * 1000 + gi, hz = cd.cj * 1000 + gj;
                    float jx = Noise.Hash(hx, hz, 1), jz = Noise.Hash(hx, hz, 2), roll = Noise.Hash(hx, hz, 3), pick = Noise.Hash(hx, hz, 4);
                    float x = x0 + (gi + 0.15f + jx * 0.7f) * step, z = z0 + (gj + 0.15f + jz * 0.7f) * step;
                    var rng = new Rng(hx * 7919 + hz * 104729);
                    PlaceOne(cd, x, z, roll, pick, rng);
                }
        }

        static bool HoleNear(float x, float z)
        {
            int i = Mathf.Clamp(Mathf.FloorToInt((x + World.Half) / World.Cell), 1, World.N - 2);
            int j = Mathf.Clamp(Mathf.FloorToInt((z + World.Half) / World.Cell), 1, World.N - 2);
            for (int dj = -1; dj <= 1; dj++)
                for (int di = -1; di <= 1; di++)
                {
                    int b = ((j + dj) * World.N + (i + di)) * 2;
                    if (World.Hole[b] || World.Hole[b + 1]) return true;
                }
            return false;
        }

        static void PlaceOne(ChunkData cd, float x, float z, float roll, float pick, Rng rng)
        {
            if (!World.InWorld(x, z, 2f)) return;
            float h = World.GroundHeight(x, z);
            if (h < 0.6f) return;
            float roadD = Roads.RoadDistAt(x, z);
            if (roadD < 2.2f) return;
            var lake = World.LakeAt(x, z, 4f);
            if (lake != null && h < lake.level + 0.5f)
            {
                if (!lake.frozen && h > lake.level - 0.6f && roll < 0.5f) Props.Reeds(cd.props, new Vector3(x, h, z), rng);
                return;
            }
            if (Places.InClearZone(x, z)) return;
            if (HoleNear(x, z)) return;
            Vector3 n = World.GroundNormal(x, z);
            Vector3 p = new Vector3(x, h, z);
            var w = World.Weights(x, z);
            bool treeOk = roadD > 4.5f;
            float snowLine = World.SnowLine(z);
            bool snowy = h > snowLine - 8f || w.snow * MathUtil.Smoothstep(300f, 380f, z) > 0.45f;
            bool beach = h < 2.8f && x * x + z * z > 420f * 420f && w.desert < 0.8f;

            // steep ground: rocks only
            if (n.y < 0.72f)
            {
                if (roll < 0.07f)
                {
                    Color32 rc = w.desert > 0.4f ? MathUtil.C(178, 102, 70) : MathUtil.C(128, 124, 120);
                    float s = 0.8f + pick * 2.2f;
                    Props.Rock(cd.props, cd.propsFar, cd.propCol, p, new Vector3(s * 1.2f, s * 0.8f, s), rng, rc, snowy && n.y > 0.5f);
                    cd.rocks++;
                }
                return;
            }

            if (beach)
            {
                if (roll < 0.006f) { Props.Log(cd.props, p, pick * 360f, 3f + pick * 2f, rng); cd.small++; }
                else if (roll < 0.02f) { Props.Rock(cd.props, null, cd.propCol, p, new Vector3(1f, 0.6f, 0.9f) * (0.6f + pick), rng, MathUtil.C(150, 146, 138), false); cd.rocks++; }
                else if (roll < 0.06f && h > 1.6f) { Props.Grass(cd.props, p, rng, MathUtil.C(176, 176, 110), 0.9f); cd.small++; }
                return;
            }

            // choose a biome for this spot by weight
            float r = pick;
            if ((r -= w.desert) < 0f) { Desert(cd, p, roll, rng, treeOk, h); return; }
            if (snowy) { Snowy(cd, p, roll, rng, treeOk, h); return; }
            if ((r -= w.forest) < 0f) { Forest(cd, p, roll, rng, treeOk, x, z); return; }
            if ((r -= w.alpine) < 0f) { Alpine(cd, p, roll, rng, treeOk); return; }
            if ((r -= w.snow) < 0f) { Alpine(cd, p, roll, rng, treeOk); return; }
            if ((r -= w.farm) < 0f) { Farm(cd, p, roll, rng, treeOk, x, z); return; }
            Meadow(cd, p, roll, rng, treeOk);
        }

        static void Forest(ChunkData cd, Vector3 p, float roll, Rng rng, bool treeOk, float x, float z)
        {
            float dens = 0.30f + 0.16f * Noise.Fbm(x / 90f + 20f, z / 90f, 2);
            if (treeOk && roll < dens)
            {
                float t = rng.Value(), s = 0.85f + rng.Value() * 0.5f;
                bool autumn = Noise.Fbm(x / 140f - 7f, z / 140f + 3f, 2) > 0.28f && rng.Chance(0.6f);
                if (t < 0.55f) Props.Oak(cd.props, cd.propsFar, cd.propCol, p, s, rng, autumn);
                else if (t < 0.82f) Props.Pine(cd.props, cd.propsFar, cd.propCol, p, s * 1.1f, rng, false);
                else Props.Birch(cd.props, cd.propsFar, cd.propCol, p, s, rng);
                cd.trees++;
                return;
            }
            roll = (roll - dens) / (1f - dens);
            if (roll < 0.10f) { Props.Shrub(cd.props, p, 1f + rng.Value() * 0.6f, rng, MathUtil.C(74, 126, 56)); cd.small++; }
            else if (roll < 0.13f) { Props.Rock(cd.props, null, cd.propCol, p, new Vector3(1.1f, 0.7f, 1f) * (0.6f + rng.Value()), rng, MathUtil.C(124, 124, 118), false); cd.rocks++; }
            else if (roll < 0.16f) { Props.Mushrooms(cd.props, p, rng); cd.small++; }
            else if (roll < 0.18f) { Props.Log(cd.props, p, rng.Value() * 360f, 2.5f + rng.Value() * 2f, rng); cd.small++; }
            else if (roll < 0.30f) { Props.Grass(cd.props, p, rng, MathUtil.C(84, 140, 60)); cd.small++; }
            else if (roll < 0.34f) { Props.Flowers(cd.props, p, rng, rng.Pick(FlowerCols)); cd.small++; }
        }

        static void Meadow(ChunkData cd, Vector3 p, float roll, Rng rng, bool treeOk)
        {
            if (treeOk && roll < 0.035f) { Props.Oak(cd.props, cd.propsFar, cd.propCol, p, 1f + rng.Value() * 0.4f, rng, rng.Chance(0.15f)); cd.trees++; }
            else if (roll < 0.06f) { Props.Shrub(cd.props, p, 1f + rng.Value() * 0.5f, rng, MathUtil.C(96, 148, 64)); cd.small++; }
            else if (roll < 0.075f) { Props.Rock(cd.props, null, cd.propCol, p, new Vector3(1f, 0.6f, 0.9f) * (0.6f + rng.Value()), rng, MathUtil.C(140, 136, 128), false); cd.rocks++; }
            else if (roll < 0.20f) { Props.Flowers(cd.props, p, rng, rng.Pick(FlowerCols)); cd.small++; }
            else if (roll < 0.42f) { Props.Grass(cd.props, p, rng, MathUtil.C(118, 170, 72)); cd.small++; }
        }

        static void Farm(ChunkData cd, Vector3 p, float roll, Rng rng, bool treeOk, float x, float z)
        {
            if (treeOk && roll < 0.012f) { Props.Oak(cd.props, cd.propsFar, cd.propCol, p, 1.1f + rng.Value() * 0.3f, rng, false); cd.trees++; }
            else if (roll < 0.05f) { Props.Grass(cd.props, p, rng, MathUtil.C(170, 180, 90), 0.8f); cd.small++; }
            else if (roll < 0.06f) { Props.Flowers(cd.props, p, rng, MathUtil.C(250, 220, 70)); cd.small++; }
        }

        static void Alpine(ChunkData cd, Vector3 p, float roll, Rng rng, bool treeOk)
        {
            if (treeOk && roll < 0.22f) { Props.Pine(cd.props, cd.propsFar, cd.propCol, p, 0.9f + rng.Value() * 0.6f, rng, false); cd.trees++; }
            else if (roll < 0.37f) { float s = 0.7f + rng.Value() * 1.8f; Props.Rock(cd.props, cd.propsFar, cd.propCol, p, new Vector3(s * 1.2f, s * 0.8f, s), rng, MathUtil.C(132, 128, 122), false); cd.rocks++; }
            else if (roll < 0.42f) { Props.Shrub(cd.props, p, 0.9f + rng.Value() * 0.4f, rng, MathUtil.C(84, 128, 64)); cd.small++; }
            else if (roll < 0.55f) { Props.Grass(cd.props, p, rng, MathUtil.C(110, 150, 76)); cd.small++; }
            else if (roll < 0.58f) { Props.Flowers(cd.props, p, rng, rng.Pick(FlowerCols)); cd.small++; }
        }

        static void Snowy(ChunkData cd, Vector3 p, float roll, Rng rng, bool treeOk, float h)
        {
            bool aboveTrees = h > 150f;
            if (treeOk && !aboveTrees && roll < 0.2f) { Props.Pine(cd.props, cd.propsFar, cd.propCol, p, 0.9f + rng.Value() * 0.6f, rng, true); cd.trees++; }
            else if (roll < 0.31f) { float s = 0.8f + rng.Value() * 2f; Props.Rock(cd.props, cd.propsFar, cd.propCol, p, new Vector3(s * 1.2f, s * 0.8f, s), rng, MathUtil.C(118, 120, 128), true); cd.rocks++; }
            else if (!aboveTrees && roll < 0.325f) { Props.DeadTree(cd.props, cd.propCol, p, 0.9f, rng, MathUtil.C(110, 100, 92)); cd.trees++; }
        }

        static void Desert(ChunkData cd, Vector3 p, float roll, Rng rng, bool treeOk, float h)
        {
            if (treeOk && roll < 0.03f) { Props.Saguaro(cd.props, cd.propsFar, cd.propCol, p, 0.8f + rng.Value() * 0.5f, rng); cd.trees++; }
            else if (roll < 0.055f) { Props.PricklyPear(cd.props, p, 0.9f + rng.Value() * 0.5f, rng); cd.small++; }
            else if (roll < 0.07f) { Props.BarrelCactus(cd.props, p, 0.8f + rng.Value() * 0.6f, rng); cd.small++; }
            else if (roll < 0.14f) { Props.Shrub(cd.props, p, 0.8f + rng.Value() * 0.5f, rng, MathUtil.C(156, 160, 116)); cd.small++; }
            else if (roll < 0.17f) { float s = 0.6f + rng.Value() * 1.6f; Props.Rock(cd.props, cd.propsFar, cd.propCol, p, new Vector3(s * 1.3f, s * 0.7f, s), rng, MathUtil.C(186, 112, 76), false); cd.rocks++; }
            else if (treeOk && roll < 0.175f) { Props.DeadTree(cd.props, cd.propCol, p, 0.8f, rng, MathUtil.C(150, 126, 100)); cd.trees++; }
            else if (roll < 0.185f) { Props.Tumbleweed(cd.props, p, 0.9f + rng.Value() * 0.5f, rng); cd.small++; }
            else if (roll < 0.21f) { Props.Grass(cd.props, p, rng, MathUtil.C(190, 176, 110), 0.6f); cd.small++; }
        }
    }
}
