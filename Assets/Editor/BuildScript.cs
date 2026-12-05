using System;
using System.IO;
using UnityEditor;
using UnityEditor.Build;
using UnityEditor.Build.Reporting;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.Rendering;

namespace Backroads.EditorTools
{
    /// <summary>
    /// One-click Android build. The whole game is generated at runtime, so the scene is just an empty
    /// shell created here. Used by CI (GameCI buildMethod) and by the Backroads menu in the editor.
    /// </summary>
    public static class BuildScript
    {
        const string ScenePath = "Assets/Scenes/Main.unity";
        const string KeystorePath = "Keystore/backroads.keystore";
        const string KeystorePass = "backroads-island";
        const string KeyAlias = "backroads";

        [MenuItem("Backroads/Build Android APK")]
        public static void BuildFromMenu()
        {
            string path = Path.Combine("Builds", "Backroads.apk");
            if (Build(path)) EditorUtility.RevealInFinder(path);
        }

        [MenuItem("Backroads/Prepare Scene")]
        public static void PrepareFromMenu()
        {
            EnsureScene();
            ConfigurePlayer();
        }

        /// <summary>
        /// Unity Build Automation (cloud.unity.com) pre-export hook. Put
        /// <c>Backroads.EditorTools.BuildScript.PreExport</c> in the build target's
        /// Advanced settings → Script hooks → Pre-export method.
        /// </summary>
        public static void PreExport()
        {
            Debug.Log("[Backroads] Pre-export: applying Android player settings");
            EnsureScene();
            ConfigurePlayer();
        }

        /// <summary>Entry point for CI: -executeMethod Backroads.EditorTools.BuildScript.BuildAndroid</summary>
        public static void BuildAndroid()
        {
            string path = Arg("-customBuildPath");
            if (string.IsNullOrEmpty(path)) path = "build/Android/Backroads.apk";
            if (!path.EndsWith(".apk", StringComparison.OrdinalIgnoreCase)) path = Path.Combine(path, "Backroads.apk");
            bool ok = false;
            try { ok = Build(path); }
            catch (Exception e) { Debug.LogError("Build failed: " + e); }
            EditorApplication.Exit(ok ? 0 : 1);
        }

        static bool Build(string path)
        {
            if (EditorUserBuildSettings.activeBuildTarget != BuildTarget.Android)
                EditorUserBuildSettings.SwitchActiveBuildTarget(BuildTargetGroup.Android, BuildTarget.Android);
            EnsureScene();
            ConfigurePlayer();
            string dir = Path.GetDirectoryName(Path.GetFullPath(path));
            if (!string.IsNullOrEmpty(dir)) Directory.CreateDirectory(dir);
            var opts = new BuildPlayerOptions
            {
                scenes = new[] { ScenePath },
                locationPathName = path,
                target = BuildTarget.Android,
                targetGroup = BuildTargetGroup.Android,
                options = BuildOptions.None,
            };
            BuildReport report = BuildPipeline.BuildPlayer(opts);
            var s = report.summary;
            Debug.Log("[Backroads] Build " + s.result + " -> " + path + " (" + (s.totalSize / (1024 * 1024)) + " MB, " + s.totalTime + ")");
            return s.result == BuildResult.Succeeded;
        }

        static void EnsureScene()
        {
            if (!File.Exists(ScenePath))
            {
                Directory.CreateDirectory(Path.GetDirectoryName(ScenePath));
                var scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);
                EditorSceneManager.SaveScene(scene, ScenePath);
                AssetDatabase.Refresh();
            }
            EditorBuildSettings.scenes = new[] { new EditorBuildSettingsScene(ScenePath, true) };
        }

        static void ConfigurePlayer()
        {
            var android = NamedBuildTarget.Android;
            PlayerSettings.companyName = "Jesse Northup";
            PlayerSettings.productName = "Backroads";
            PlayerSettings.SetApplicationIdentifier(android, "com.jessenorthup.backroads");
            PlayerSettings.SetScriptingBackend(android, ScriptingImplementation.IL2CPP);
            PlayerSettings.SetManagedStrippingLevel(android, ManagedStrippingLevel.Low);
            PlayerSettings.Android.targetArchitectures = AndroidArchitecture.ARM64;
            PlayerSettings.Android.minSdkVersion = AndroidSdkVersions.AndroidApiLevel26;
            PlayerSettings.Android.targetSdkVersion = AndroidSdkVersions.AndroidApiLevelAuto;
            PlayerSettings.Android.renderOutsideSafeArea = true;
            PlayerSettings.colorSpace = ColorSpace.Gamma;
            PlayerSettings.SetUseDefaultGraphicsAPIs(BuildTarget.Android, false);
            PlayerSettings.SetGraphicsAPIs(BuildTarget.Android, new[] { GraphicsDeviceType.Vulkan, GraphicsDeviceType.OpenGLES3 });
            PlayerSettings.defaultInterfaceOrientation = UIOrientation.AutoRotation;
            PlayerSettings.allowedAutorotateToLandscapeLeft = true;
            PlayerSettings.allowedAutorotateToLandscapeRight = true;
            PlayerSettings.allowedAutorotateToPortrait = false;
            PlayerSettings.allowedAutorotateToPortraitUpsideDown = false;
            PlayerSettings.runInBackground = false;
            PlayerSettings.SplashScreen.show = false;
            PlayerSettings.SplashScreen.showUnityLogo = false;

            // version code = minutes since 2026-01-01, so every build (GitHub or Unity cloud) installs over the last one
            var now = DateTime.UtcNow;
            int code = Math.Max(1, (int)(now - new DateTime(2026, 1, 1, 0, 0, 0, DateTimeKind.Utc)).TotalMinutes);
            PlayerSettings.bundleVersion = "1." + now.ToString("yyMMdd.HHmm");
            PlayerSettings.Android.bundleVersionCode = code;

            EditorUserBuildSettings.buildAppBundle = false;
            EditorUserBuildSettings.exportAsGoogleAndroidProject = false;

            // a stable signing key so new builds install over old ones
            string ks = Path.GetFullPath(KeystorePath);
            if (File.Exists(ks))
            {
                PlayerSettings.Android.useCustomKeystore = true;
                PlayerSettings.Android.keystoreName = ks;
                PlayerSettings.Android.keystorePass = KeystorePass;
                PlayerSettings.Android.keyaliasName = KeyAlias;
                PlayerSettings.Android.keyaliasPass = KeystorePass;
            }
            else PlayerSettings.Android.useCustomKeystore = false;

            SetIcon();
            UseLegacyInput();
            AssetDatabase.SaveAssets();
        }

        static void SetIcon()
        {
            const string iconPath = "Assets/Icon/icon.png";
            var tex = AssetDatabase.LoadAssetAtPath<Texture2D>(iconPath);
            if (tex == null) return;
            PlayerSettings.SetIcons(NamedBuildTarget.Unknown, new[] { tex }, IconKind.Any);
        }

        /// <summary>The game reads touches through the classic Input Manager.</summary>
        static void UseLegacyInput()
        {
            var assets = AssetDatabase.LoadAllAssetsAtPath("ProjectSettings/ProjectSettings.asset");
            if (assets == null || assets.Length == 0) return;
            var so = new SerializedObject(assets[0]);
            var prop = so.FindProperty("activeInputHandler");
            if (prop != null && prop.intValue != 0)
            {
                prop.intValue = 0;
                so.ApplyModifiedProperties();
            }
        }

        static string Arg(string name)
        {
            var args = Environment.GetCommandLineArgs();
            for (int i = 0; i < args.Length - 1; i++)
                if (args[i] == name) return args[i + 1];
            return null;
        }
    }
}
