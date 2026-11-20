using System.Collections.Generic;
using UnityEngine;

public sealed class KingdomPrototypeController : MonoBehaviour
{
    private const int GridRadius = 4;
    private const float CellSize = 4f;

    private readonly HashSet<Vector2Int> occupiedCells = new HashSet<Vector2Int>();
    private Camera kingdomCamera;
    private Transform cameraTarget;
    private Material landMaterialA;
    private Material landMaterialB;
    private Material stoneMaterial;
    private Material roofMaterial;
    private Material grassMaterial;

    private string selectedStructure = "House";
    private int placedStructures;
    private float yaw = 38f;
    private float pitch = 48f;
    private float distance = 48f;
    private bool groundView;

    private void Start()
    {
        Application.targetFrameRate = 60;
        CreateMaterials();
        CreateWorld();
        CreateCamera();
        CreateLighting();
        UpdateCameraPose();
    }

    private void Update()
    {
        HandleCameraInput();
        HandlePlacementInput();
        UpdateCameraPose();
    }

    private void CreateMaterials()
    {
        landMaterialA = MakeMaterial(new Color(0.31f, 0.48f, 0.30f));
        landMaterialB = MakeMaterial(new Color(0.36f, 0.53f, 0.33f));
        stoneMaterial = MakeMaterial(new Color(0.56f, 0.57f, 0.54f));
        roofMaterial = MakeMaterial(new Color(0.48f, 0.20f, 0.16f));
        grassMaterial = MakeMaterial(new Color(0.23f, 0.39f, 0.23f));
    }

    private Material MakeMaterial(Color color)
    {
        Shader shader = Shader.Find("Universal Render Pipeline/Lit");
        if (shader == null) shader = Shader.Find("Standard");
        Material material = new Material(shader);
        material.color = color;
        return material;
    }

    private void CreateWorld()
    {
        GameObject ground = GameObject.CreatePrimitive(PrimitiveType.Plane);
        ground.name = "KingdomGround";
        ground.transform.localScale = new Vector3(4.2f, 1f, 4.2f);
        ground.GetComponent<Renderer>().sharedMaterial = grassMaterial;

        for (int x = -GridRadius; x <= GridRadius; x++)
        {
            for (int z = -GridRadius; z <= GridRadius; z++)
            {
                GameObject cell = GameObject.CreatePrimitive(PrimitiveType.Cube);
                cell.name = "LandCell_" + x + "_" + z;
                cell.transform.position = new Vector3(x * CellSize, 0.08f, z * CellSize);
                cell.transform.localScale = new Vector3(CellSize - 0.12f, 0.12f, CellSize - 0.12f);
                cell.GetComponent<Renderer>().sharedMaterial = ((x + z) & 1) == 0 ? landMaterialA : landMaterialB;
            }
        }

        CreateRoad(new Vector3(0f, 0.16f, -9f), new Vector3(1.5f, 0.12f, 18f));
        CreateRoad(new Vector3(0f, 0.17f, 0f), new Vector3(18f, 0.12f, 1.2f));

        CreateCastle();
        CreateHouse(new Vector3(-12f, 0.2f, 8f));
        CreateHouse(new Vector3(12f, 0.2f, 8f));
        CreateFarm(new Vector3(-12f, 0.2f, -8f));
        CreateFarm(new Vector3(12f, 0.2f, -8f));

        CreateTree(new Vector3(-16f, 0f, 15f));
        CreateTree(new Vector3(16f, 0f, 15f));
        CreateTree(new Vector3(-16f, 0f, -15f));
        CreateTree(new Vector3(16f, 0f, -15f));

        occupiedCells.Add(Vector2Int.zero);
        occupiedCells.Add(new Vector2Int(-3, 2));
        occupiedCells.Add(new Vector2Int(3, 2));
        occupiedCells.Add(new Vector2Int(-3, -2));
        occupiedCells.Add(new Vector2Int(3, -2));
    }

    private void CreateCastle()
    {
        CreateBlock("Castle Courtyard", new Vector3(0f, 0.42f, 0f), new Vector3(9f, 0.55f, 9f), stoneMaterial);
        CreateBlock("Royal Keep", new Vector3(0f, 2.7f, 0f), new Vector3(3.8f, 5f, 3.8f), stoneMaterial);
        CreateCone("Keep Roof", new Vector3(0f, 5.7f, 0f), 2.7f, 2.2f, roofMaterial);

        Vector3[] towerPositions =
        {
            new Vector3(-4f, 1.7f, -4f),
            new Vector3(4f, 1.7f, -4f),
            new Vector3(-4f, 1.7f, 4f),
            new Vector3(4f, 1.7f, 4f)
        };

        for (int i = 0; i < towerPositions.Length; i++)
        {
            Vector3 p = towerPositions[i];
            CreateCylinder("Castle Tower", p, new Vector3(1.15f, 3.2f, 1.15f), stoneMaterial);
            CreateCone("Tower Roof", p + Vector3.up * 2.15f, 0.95f, 1.65f, roofMaterial);
        }

        CreateBlock("North Wall", new Vector3(0f, 1.35f, 4.35f), new Vector3(8.2f, 2f, 0.42f), stoneMaterial);
        CreateBlock("South Wall Left", new Vector3(-2.7f, 1.35f, -4.35f), new Vector3(2.8f, 2f, 0.42f), stoneMaterial);
        CreateBlock("South Wall Right", new Vector3(2.7f, 1.35f, -4.35f), new Vector3(2.8f, 2f, 0.42f), stoneMaterial);
        CreateBlock("West Wall", new Vector3(-4.35f, 1.35f, 0f), new Vector3(0.42f, 2f, 8.2f), stoneMaterial);
        CreateBlock("East Wall", new Vector3(4.35f, 1.35f, 0f), new Vector3(0.42f, 2f, 8.2f), stoneMaterial);
        CreateBlock("Castle Gate", new Vector3(0f, 1.1f, -4.35f), new Vector3(2.1f, 1.55f, 0.5f), roofMaterial);
    }

    private void CreateRoad(Vector3 position, Vector3 scale)
    {
        CreateBlock("Kingdom Road", position, scale, stoneMaterial);
    }

    private void CreateHouse(Vector3 position)
    {
        CreateBlock("House", position + Vector3.up * 1f, new Vector3(2.5f, 1.9f, 2.4f), stoneMaterial);
        CreateCone("House Roof", position + Vector3.up * 2.2f, 1.85f, 1.55f, roofMaterial);
        CreateBlock("House Door", position + new Vector3(0f, 0.55f, -1.22f), new Vector3(0.55f, 1.1f, 0.12f), roofMaterial);
    }

    private void CreateFarm(Vector3 position)
    {
        CreateBlock("Farm Plot", position + Vector3.up * 0.18f, new Vector3(3.3f, 0.22f, 3.3f), newMaterial(new Color(0.39f, 0.29f, 0.17f)));
        for (int row = -1; row <= 1; row++)
        {
            CreateBlock("Crop Row", position + new Vector3(0f, 0.42f, row * 0.8f), new Vector3(2.8f, 0.28f, 0.22f), grassMaterial);
        }
    }

    private Material newMaterial(Color color)
    {
        return MakeMaterial(color);
    }

    private void CreateTree(Vector3 position)
    {
        CreateCylinder("Tree Trunk", position + Vector3.up * 0.8f, new Vector3(0.35f, 1.6f, 0.35f), roofMaterial);
        CreateSphere("Tree Crown", position + Vector3.up * 2.1f, new Vector3(2f, 2.1f, 2f), grassMaterial);
    }

    private void CreateCamera()
    {
        GameObject target = new GameObject("KingdomCameraTarget");
        target.transform.position = Vector3.zero;
        cameraTarget = target.transform;

        GameObject cameraObject = new GameObject("KingdomCamera");
        kingdomCamera = cameraObject.AddComponent<Camera>();
        kingdomCamera.tag = "MainCamera";
        kingdomCamera.fieldOfView = 55f;
        cameraObject.AddComponent<AudioListener>();
    }

    private void CreateLighting()
    {
        GameObject lightObject = new GameObject("KingdomSun");
        Light sun = lightObject.AddComponent<Light>();
        sun.type = LightType.Directional;
        sun.intensity = 1.15f;
        lightObject.transform.rotation = Quaternion.Euler(48f, -32f, 0f);
        RenderSettings.ambientLight = new Color(0.65f, 0.66f, 0.62f);
    }

    private void HandleCameraInput()
    {
        if (groundView)
        {
            Quaternion heading = Quaternion.Euler(0f, yaw, 0f);
            Vector3 forward = heading * Vector3.forward;
            Vector3 right = heading * Vector3.right;
            float horizontal = Input.GetAxisRaw("Horizontal");
            float vertical = Input.GetAxisRaw("Vertical");
            cameraTarget.position += (right * horizontal + forward * vertical) * (8f * Time.deltaTime);

            if (Input.GetMouseButton(0))
            {
                yaw += Input.GetAxis("Mouse X") * 3f;
            }

            if (Input.touchCount == 1)
            {
                Touch groundTouch = Input.GetTouch(0);
                if (groundTouch.phase == TouchPhase.Moved && groundTouch.position.y < Screen.height - 240f)
                {
                    Vector3 swipeMove = (right * -groundTouch.deltaPosition.x + forward * -groundTouch.deltaPosition.y) * 0.035f;
                    cameraTarget.position += swipeMove;
                }
            }

            cameraTarget.position = new Vector3(
                Mathf.Clamp(cameraTarget.position.x, -14f, 14f),
                0f,
                Mathf.Clamp(cameraTarget.position.z, -14f, 14f));
            return;
        }

        if (Input.GetMouseButton(0))
        {
            Vector2 delta = new Vector2(Input.GetAxis("Mouse X"), Input.GetAxis("Mouse Y"));
            yaw += delta.x * 4f;
            pitch = Mathf.Clamp(pitch - delta.y * 4f, 20f, 78f);
        }

        if (Input.mouseScrollDelta.y != 0f)
        {
            distance = Mathf.Clamp(distance - Input.mouseScrollDelta.y * 3f, 18f, 70f);
        }

        if (Input.touchCount == 1)
        {
            Touch touch = Input.GetTouch(0);
            if (touch.phase == TouchPhase.Moved && touch.position.y > 150f)
            {
                yaw += touch.deltaPosition.x * 0.18f;
                pitch = Mathf.Clamp(pitch - touch.deltaPosition.y * 0.12f, 20f, 78f);
            }
        }
        else if (Input.touchCount == 2)
        {
            Touch a = Input.GetTouch(0);
            Touch b = Input.GetTouch(1);
            Vector2 previousA = a.position - a.deltaPosition;
            Vector2 previousB = b.position - b.deltaPosition;
            float previousDistance = Vector2.Distance(previousA, previousB);
            float currentDistance = Vector2.Distance(a.position, b.position);
            distance = Mathf.Clamp(distance + (previousDistance - currentDistance) * 0.035f, 18f, 70f);
        }
    }

    private void HandlePlacementInput()
    {
        if (groundView) return;

        if (Input.GetMouseButtonDown(0))
        {
            Vector3 pointer = Input.mousePosition;
            if (pointer.x > 300f || pointer.y < Screen.height - 240f)
            {
                TryPlaceAt(pointer);
            }
        }

        if (Input.touchCount == 1)
        {
            Touch touch = Input.GetTouch(0);
            if (touch.phase == TouchPhase.Ended && touch.position.y < Screen.height - 240f)
            {
                TryPlaceAt(touch.position);
            }
        }
    }

    private void TryPlaceAt(Vector2 screenPosition)
    {
        Ray ray = kingdomCamera.ScreenPointToRay(screenPosition);
        RaycastHit hit;
        if (!Physics.Raycast(ray, out hit, 250f)) return;

        if (hit.collider.gameObject.name != "KingdomGround" &&
            !hit.collider.gameObject.name.StartsWith("LandCell_"))
        {
            return;
        }

        int x = Mathf.RoundToInt(hit.point.x / CellSize);
        int z = Mathf.RoundToInt(hit.point.z / CellSize);
        if (Mathf.Abs(x) > GridRadius || Mathf.Abs(z) > GridRadius) return;

        Vector2Int cell = new Vector2Int(x, z);
        if (!occupiedCells.Add(cell)) return;

        Vector3 position = new Vector3(x * CellSize, 0.2f, z * CellSize);
        if (selectedStructure == "House")
        {
            CreateHouse(position);
        }
        else if (selectedStructure == "Farm")
        {
            CreateFarm(position);
        }
        else
        {
            CreateWatchTower(position);
        }

        placedStructures++;
    }

    private void CreateWatchTower(Vector3 position)
    {
        CreateCylinder("Kingdom Watchtower", position + Vector3.up * 1.8f, new Vector3(1.15f, 3.6f, 1.15f), stoneMaterial);
        CreateBlock("Tower Platform", position + Vector3.up * 3.5f, new Vector3(2f, 0.35f, 2f), roofMaterial);
        CreateCone("Tower Roof", position + Vector3.up * 4f, 1.35f, 1.6f, roofMaterial);
    }

    private void UpdateCameraPose()
    {
        if (kingdomCamera == null || cameraTarget == null) return;

        if (groundView)
        {
            Quaternion groundRotation = Quaternion.Euler(0f, yaw, 0f);
            Vector3 groundOffset = groundRotation * new Vector3(0f, 2.8f, -9f);
            kingdomCamera.transform.position = cameraTarget.position + groundOffset;
            kingdomCamera.transform.LookAt(cameraTarget.position + Vector3.up * 1.6f);
            return;
        }

        Quaternion rotation = Quaternion.Euler(pitch, yaw, 0f);
        Vector3 offset = rotation * new Vector3(0f, 0f, -distance);
        kingdomCamera.transform.position = cameraTarget.position + offset;
        kingdomCamera.transform.LookAt(cameraTarget.position);
    }

    private void OnGUI()
    {
        GUI.Box(new Rect(12f, 12f, 300f, 154f), "YOUR KINGDOM");
        GUI.Label(new Rect(26f, 42f, 270f, 28f), "Placed structures: " + placedStructures);
        GUI.Label(new Rect(26f, 68f, 270f, 28f), "Selected: " + selectedStructure);

        if (GUI.Button(new Rect(24f, 98f, 82f, 42f), "HOUSE")) selectedStructure = "House";
        if (GUI.Button(new Rect(112f, 98f, 82f, 42f), "FARM")) selectedStructure = "Farm";
        if (GUI.Button(new Rect(200f, 98f, 82f, 42f), "TOWER")) selectedStructure = "Tower";

        if (GUI.Button(new Rect(12f, 174f, 300f, 44f), groundView ? "KINGDOM OVERVIEW" : "GROUND VIEW"))
        {
            groundView = !groundView;
        }

        GUI.Label(new Rect(14f, Screen.height - 32f, 360f, 24f), "Drag to rotate • Pinch / scroll to zoom • Tap empty land to build");
    }

    private void CreateBlock(string objectName, Vector3 position, Vector3 scale, Material material)
    {
        GameObject block = GameObject.CreatePrimitive(PrimitiveType.Cube);
        block.name = objectName;
        block.transform.position = position;
        block.transform.localScale = scale;
        block.GetComponent<Renderer>().sharedMaterial = material;
    }

    private void CreateCylinder(string objectName, Vector3 position, Vector3 scale, Material material)
    {
        GameObject cylinder = GameObject.CreatePrimitive(PrimitiveType.Cylinder);
        cylinder.name = objectName;
        cylinder.transform.position = position;
        cylinder.transform.localScale = scale;
        cylinder.GetComponent<Renderer>().sharedMaterial = material;
    }

    private void CreateSphere(string objectName, Vector3 position, Vector3 scale, Material material)
    {
        GameObject sphere = GameObject.CreatePrimitive(PrimitiveType.Sphere);
        sphere.name = objectName;
        sphere.transform.position = position;
        sphere.transform.localScale = scale;
        sphere.GetComponent<Renderer>().sharedMaterial = material;
    }

    private void CreateCone(string objectName, Vector3 position, float radius, float height, Material material)
    {
        GameObject cone = new GameObject(objectName);
        cone.transform.position = position;
        MeshFilter filter = cone.AddComponent<MeshFilter>();
        MeshRenderer renderer = cone.AddComponent<MeshRenderer>();
        renderer.sharedMaterial = material;

        const int segments = 16;
        Vector3[] vertices = new Vector3[segments + 1];
        int[] triangles = new int[segments * 3];
        vertices[0] = new Vector3(0f, height, 0f);

        for (int i = 0; i < segments; i++)
        {
            float angle = Mathf.PI * 2f * i / segments;
            vertices[i + 1] = new Vector3(Mathf.Cos(angle) * radius, 0f, Mathf.Sin(angle) * radius);
            int next = (i + 1) % segments;
            triangles[i * 3] = 0;
            triangles[i * 3 + 1] = i + 1;
            triangles[i * 3 + 2] = next + 1;
        }

        Mesh mesh = new Mesh();
        mesh.name = objectName + " Mesh";
        mesh.vertices = vertices;
        mesh.triangles = triangles;
        mesh.RecalculateNormals();
        filter.sharedMesh = mesh;
    }
}
