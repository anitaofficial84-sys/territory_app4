using System.IO;
using UnityEditor;
using UnityEditor.SceneManagement;
using UnityEngine;
using UnityEngine.SceneManagement;

public static class KingdomPrototypeSetup
{
    private const string ScenePath = "Assets/Scenes/KingdomPrototype.unity";

    [MenuItem("Territory/Build Kingdom Prototype Scene")]
    public static void BuildScene()
    {
        if (!Directory.Exists("Assets/Scenes"))
        {
            Directory.CreateDirectory("Assets/Scenes");
            AssetDatabase.Refresh();
        }

        Scene scene = EditorSceneManager.NewScene(NewSceneSetup.EmptyScene, NewSceneMode.Single);
        GameObject root = new GameObject("KingdomPrototype");
        root.AddComponent<KingdomPrototypeController>();

        EditorSceneManager.SaveScene(scene, ScenePath);

        EditorBuildSettingsScene[] currentScenes = EditorBuildSettings.scenes;
        bool alreadyIncluded = false;
        foreach (EditorBuildSettingsScene buildScene in currentScenes)
        {
            if (buildScene.path == ScenePath)
            {
                alreadyIncluded = true;
                break;
            }
        }

        if (!alreadyIncluded)
        {
            EditorBuildSettingsScene[] updatedScenes = new EditorBuildSettingsScene[currentScenes.Length + 1];
            currentScenes.CopyTo(updatedScenes, 0);
            updatedScenes[updatedScenes.Length - 1] = new EditorBuildSettingsScene(ScenePath, true);
            EditorBuildSettings.scenes = updatedScenes;
        }

        AssetDatabase.SaveAssets();
        Debug.Log("Kingdom prototype scene created at " + ScenePath);
    }
}
