using System.Collections.Generic;
using UnityEngine;

namespace Backroads
{
    public enum PlaceKind
    {
        Village, Diner, Canyon, Arch, CrystalCave, Mine, PlaneWreck, Dunes, Farm, Lighthouse, Lake, Cabin, Campsite,
        Lookout, Tunnel, SkiLodge, FrozenLake, Observatory, RadioTower, WindFarm, IceCave, Waterfall
    }

    public class Place
    {
        public string name;
        public string blurb;
        public PlaceKind kind;
        public Vector2 pos;
        public float radius;
        public float yaw;          // facing of the main structure
        public Vector3 spawnPos;   // where fast-travel drops the car (on a road)
        public float spawnYaw;
        public float clearRadius;  // props kept clear of this radius
        public float padRadius;    // flattened building pad
        public float padY;
    }

    /// <summary>Named landmarks. Positions are hand-placed against the island layout.</summary>
    public static class Places
    {
        public static readonly List<Place> All = new List<Place>();

        static Place Add(PlaceKind k, string name, string blurb, float x, float z, float radius, float yaw = 0f, float clear = -1f)
        {
            var p = new Place { kind = k, name = name, blurb = blurb, pos = new Vector2(x, z), radius = radius, yaw = yaw, clearRadius = clear < 0 ? radius * 0.8f : clear };
            All.Add(p);
            return p;
        }

        public static Place Get(PlaceKind k)
        {
            for (int i = 0; i < All.Count; i++) if (All[i].kind == k) return All[i];
            return null;
        }

        public static void Define()
        {
            All.Clear();
            Add(PlaceKind.Village, "Juniper Junction", "A sleepy crossroads town. Every road starts here.", 10f, -40f, 70f, 0f, 62f);
            Add(PlaceKind.Diner, "Rattlesnake Diner", "Gas, pie and the best neon sign in the desert.", -262f, -286f, 45f, 0f, 38f);
            Add(PlaceKind.Canyon, "Red Rock Canyon", "Layered cliffs, forty metres of sunset-colored stone.", -420f, -150f, 70f, 0f, 0f);
            Add(PlaceKind.Arch, "Sun Arch", "A natural stone bridge spanning the canyon.", -322f, -158f, 40f, 0f, 0f);
            Add(PlaceKind.CrystalCave, "Crystal Cave", "A glowing cavern straight through Table Mesa.", -470f, -440f, 50f, 0f, 0f);
            Add(PlaceKind.Mine, "Lucky Strike Mine", "An old silver mine. Watch your head.", -528f, -293f, 34f, 0f, 22f);
            Add(PlaceKind.PlaneWreck, "Crash Site", "A cargo plane that never made it home.", -170f, -620f, 36f, 30f, 28f);
            Add(PlaceKind.Farm, "Sunny Acres", "Red barn, windmill, and endless fields.", 290f, -392f, 75f, 20f, 58f);
            Add(PlaceKind.Lighthouse, "Gull Point Light", "The lighthouse on the edge of the island.", 600f, -556f, 40f, 0f, 26f);
            Add(PlaceKind.Lake, "Mirror Lake", "Still water, tall pines, perfect reflections.", 430f, 40f, 150f, 0f, 0f);
            Add(PlaceKind.Cabin, "Lakeside Cabin", "Woodsmoke and a little dock.", 380f, 138f, 36f, 200f, 30f);
            Add(PlaceKind.Campsite, "Pinecone Camp", "Tents, a campfire, and the sound of crickets.", 572f, 222f, 32f, 0f, 26f);
            Add(PlaceKind.Lookout, "Fire Lookout", "Climb high, see the whole island.", 618f, -126f, 30f, 0f, 20f);
            Add(PlaceKind.Tunnel, "Frostpeak Tunnel", "Straight through the mountain.", 40f, 462f, 60f, 0f, 0f);
            Add(PlaceKind.SkiLodge, "Powder Lodge", "Hot cocoa and a creaky chairlift.", -296f, 446f, 60f, 160f, 48f);
            Add(PlaceKind.FrozenLake, "Frozen Lake", "Thick ice. Grip not included.", -445f, 462f, 95f, 0f, 0f);
            Add(PlaceKind.Observatory, "Summit Observatory", "Closest seat to the stars.", -270f, 540f, 40f, 180f, 30f);
            Add(PlaceKind.RadioTower, "Ridge Radio Tower", "Blinking red all night long.", -204f, 284f, 30f, 0f, 16f);
            Add(PlaceKind.WindFarm, "Windy Ridge", "Giant turbines turning over the hills.", -540f, 120f, 90f, 0f, 0f);
            Add(PlaceKind.IceCave, "Blue Ice Cave", "Glacier ice glowing from within.", 298f, 470f, 40f, 0f, 0f);
            Add(PlaceKind.Dunes, "Singing Dunes", "Sand to the horizon. Floor it.", -40f, -650f, 90f, 0f, 0f);
        }

        static float PadFor(PlaceKind k)
        {
            switch (k)
            {
                case PlaceKind.Village: return 58f;
                case PlaceKind.Diner: return 30f;
                case PlaceKind.Farm: return 46f;
                case PlaceKind.Lighthouse: return 16f;
                case PlaceKind.Cabin: return 18f;
                case PlaceKind.Campsite: return 18f;
                case PlaceKind.Lookout: return 12f;
                case PlaceKind.SkiLodge: return 30f;
                case PlaceKind.Observatory: return 18f;
                case PlaceKind.RadioTower: return 12f;
                default: return 0f;
            }
        }

        /// <summary>Level the ground under buildings. Pads sit flush with the nearest road when there is one.</summary>
        public static void ApplyPads()
        {
            foreach (var pl in All)
            {
                pl.padRadius = PadFor(pl.kind);
                pl.padY = World.GroundHeight(pl.pos.x, pl.pos.y);
                if (pl.padRadius <= 0f) continue;
                if (Roads.Nearest(new Vector3(pl.pos.x, 0, pl.pos.y), out Road r, out int idx, pl.padRadius + 25f))
                    pl.padY = r.p[idx].y - 0.22f;
                float R = pl.padRadius, blend = 16f;
                int i0 = Mathf.Clamp(Mathf.FloorToInt((pl.pos.x - R - blend + World.Half) / World.Cell), 0, World.N);
                int i1 = Mathf.Clamp(Mathf.CeilToInt((pl.pos.x + R + blend + World.Half) / World.Cell), 0, World.N);
                int j0 = Mathf.Clamp(Mathf.FloorToInt((pl.pos.y - R - blend + World.Half) / World.Cell), 0, World.N);
                int j1 = Mathf.Clamp(Mathf.CeilToInt((pl.pos.y + R + blend + World.Half) / World.Cell), 0, World.N);
                for (int j = j0; j <= j1; j++)
                    for (int i = i0; i <= i1; i++)
                    {
                        int vi = World.Vi(i, j);
                        if (World.RoadDist[vi] < 5f) continue;
                        float d = Vector2.Distance(new Vector2(World.GX(i), World.GZ(j)), pl.pos);
                        if (d > R + blend) continue;
                        float t = MathUtil.Smoothstep(R, R + blend, d);
                        World.Height[vi] = Mathf.Lerp(pl.padY, World.Height[vi], t);
                    }
            }
        }

        public static Place Nearest(Vector2 p, out float dist)
        {
            Place best = null; dist = float.MaxValue;
            foreach (var pl in All)
            {
                float d = Vector2.Distance(pl.pos, p);
                if (d < dist) { dist = d; best = pl; }
            }
            return best;
        }

        public static bool InClearZone(float x, float z, float pad = 0f)
        {
            var p = new Vector2(x, z);
            for (int i = 0; i < All.Count; i++)
                if (All[i].clearRadius > 0f && Vector2.Distance(All[i].pos, p) < All[i].clearRadius + pad) return true;
            return false;
        }
    }
}
