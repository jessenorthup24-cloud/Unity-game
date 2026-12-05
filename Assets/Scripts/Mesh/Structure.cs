using System.Collections.Generic;
using UnityEngine;

namespace Backroads
{
    public enum LightKind { Halo, Point, Flicker, Blink, Beam }

    /// <summary>A light source: always a glowing halo sprite, optionally a real (vertex-lit) point light.</summary>
    public class LightSpot
    {
        public Vector3 pos;
        public Color32 color = MathUtil.C(255, 210, 150);
        public float haloSize = 1.5f;
        public float range = 0f;        // > 0 creates a real light
        public float intensity = 1f;
        public bool nightOnly = true;
        public LightKind kind = LightKind.Halo;
        public float phase;
    }

    public class ColliderBox
    {
        public Vector3 center, size;
        public Quaternion rot = Quaternion.identity;
        public ColliderBox(Vector3 c, Vector3 s, Quaternion r) { center = c; size = s; rot = r; }
    }

    public enum PartAnim { Spin, Sway, Chairlift, Bob }

    /// <summary>A separately animated piece (windmill blades, rotating beacon, chairlift chairs...).</summary>
    public class Part
    {
        public string name;
        public MeshBuilder mb = new MeshBuilder();
        public Vector3 pivot;
        public Quaternion rot = Quaternion.identity;
        public Vector3 axis = Vector3.forward;
        public float speed;
        public PartAnim anim = PartAnim.Spin;
        public bool glowMaterial;            // drawn additively (light beams)
        public List<Vector3> path;           // chairlift cable path
    }

    public enum EmitterKind { Smoke, Fire, Mist, Steam }

    public class Emitter
    {
        public EmitterKind kind;
        public Vector3 pos;
        public float scale = 1f;
    }

    public class Structure
    {
        public string name;
        public Vector3 origin;
        public MeshBuilder mb = new MeshBuilder();
        public MeshBuilder col = new MeshBuilder();
        public readonly List<ColliderBox> boxes = new List<ColliderBox>();
        public readonly List<LightSpot> lights = new List<LightSpot>();
        public readonly List<Part> parts = new List<Part>();
        public readonly List<Emitter> emitters = new List<Emitter>();
        public Vector3? iceDisk;   // frozen lake surface (center, radius in y)
        public Structure(string n) { name = n; }

        /// <summary>Box mesh + matching collider in one call (local coords of the builder transform).</summary>
        public void SolidBox(Vector3 c, Vector3 size, Color32 top, Color32 side)
        {
            mb.Box(c, size, top, side, side);
            boxes.Add(new ColliderBox(mb.X(c), new Vector3(size.x * Scale, size.y * Scale, size.z * Scale), mb.Rot));
        }

        public float Scale = 1f;
    }
}
