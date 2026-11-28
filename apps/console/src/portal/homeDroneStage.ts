import * as THREE from "three";
import { GLTFLoader } from "three/addons/loaders/GLTFLoader.js";
import { DRACOLoader } from "three/addons/loaders/DRACOLoader.js";
import { RoomEnvironment } from "three/addons/environments/RoomEnvironment.js";
import decoderWasm from "three/examples/jsm/libs/draco/gltf/draco_decoder.wasm?url";
import decoderWrapper from "three/examples/jsm/libs/draco/gltf/draco_wasm_wrapper.js?url";
import decoderScript from "three/examples/jsm/libs/draco/gltf/draco_decoder.js?url";
import modelUrl from "../../../../references/rea-city-flight/asset/out/cr30.glb?url";

type StageState = "poster" | "live";

export type HomeDroneStage = {
  readonly state: StageState;
  setVisible: (visible: boolean) => void;
  setPaused: (paused: boolean) => void;
  dispose: () => void;
};

const decoderAssets: Record<string, string> = {
  "draco_decoder.wasm": decoderWasm,
  "draco_wasm_wrapper.js": decoderWrapper,
  "draco_decoder.js": decoderScript,
};

function disposeModel(model: THREE.Object3D) {
  const geometries = new Set<THREE.BufferGeometry>();
  const materials = new Set<THREE.Material>();
  const textures = new Set<THREE.Texture>();
  model.traverse((part) => {
    if (!(part instanceof THREE.Mesh)) return;
    geometries.add(part.geometry);
    for (const material of [part.material].flat()) materials.add(material);
  });
  for (const material of materials) {
    for (const value of Object.values(material)) {
      if (value instanceof THREE.Texture) textures.add(value);
    }
    material.dispose();
  }
  for (const geometry of geometries) geometry.dispose();
  for (const texture of textures) texture.dispose();
}

function addLight(
  scene: THREE.Scene,
  color: number,
  intensity: number,
  x: number,
  y: number,
  z: number,
) {
  const light = new THREE.DirectionalLight(color, intensity);
  light.position.set(x, y, z);
  scene.add(light);
  return light;
}

function refineStudioMaterials(model: THREE.Object3D) {
  const materials = new Set<THREE.MeshStandardMaterial>();
  model.traverse((part) => {
    if (!(part instanceof THREE.Mesh)) return;
    for (const material of [part.material].flat()) {
      if (material instanceof THREE.MeshStandardMaterial)
        materials.add(material);
    }
  });

  for (const material of materials) {
    // Preserve polished optics and the original texture maps.
    if (/镜头|前视窗/.test(material.name)) continue;
    const fairing = material.name.startsWith("整流罩");
    const brushedMetal = material.name.startsWith("铝合金");
    const darkFrame = /碳纤维|阳极氧化铝 · 深空灰|合金钢/.test(material.name);
    const motorCaps = material.name.endsWith("能量黄");
    const cargoShell = material.name.endsWith("石墨装甲");
    if (fairing) {
      material.color.multiplyScalar(0.78);
      material.roughness = 0.42;
      material.metalness = 0.72;
    } else if (brushedMetal) {
      material.roughness = 0.38;
    } else if (darkFrame || cargoShell) {
      material.color.multiplyScalar(0.66);
      material.roughness = Math.max(
        material.roughness,
        cargoShell ? 0.69 : 0.48,
      );
      material.metalness *= cargoShell ? 0.45 : 0.84;
    } else if (motorCaps) {
      material.color.multiplyScalar(0.57);
      material.roughness = 0.44;
    } else {
      material.metalness *= 0.68;
    }
    if (material instanceof THREE.MeshPhysicalMaterial) {
      material.clearcoat *= fairing || darkFrame ? 0.36 : 0.18;
      material.clearcoatRoughness = 0.45;
    }
    if (material.emissiveIntensity > 1) material.emissiveIntensity *= 0.6;
  }
}

// Damped spring displacement used for the entrance camera and lift.
function spring(time: number) {
  return (
    1 -
    Math.exp(-4.5 * time) *
      (Math.cos(7.2 * time) + (4.5 / 7.2) * Math.sin(7.2 * time))
  );
}

function createEnvironment(renderer: THREE.WebGLRenderer) {
  const room = new RoomEnvironment();
  const generator = new THREE.PMREMGenerator(renderer);
  try {
    return generator.fromScene(room, 0.025);
  } finally {
    room.dispose();
    generator.dispose();
  }
}

export function mountHomeDrone(
  host: HTMLElement,
  onState: (state: StageState) => void,
  startPaused: boolean,
): HomeDroneStage {
  const renderer = new THREE.WebGLRenderer({
    alpha: true,
    antialias: true,
    powerPreference: "low-power",
  });
  renderer.setPixelRatio(Math.min(window.devicePixelRatio, 1.6));
  renderer.setClearColor(0x000000, 0);
  renderer.toneMapping = THREE.ACESFilmicToneMapping;
  renderer.toneMappingExposure = 1.02;
  renderer.domElement.setAttribute("aria-hidden", "true");
  renderer.domElement.className = "home-drone-canvas";
  host.appendChild(renderer.domElement);

  const scene = new THREE.Scene();
  let environment: THREE.WebGLRenderTarget;
  try {
    environment = createEnvironment(renderer);
  } catch (error) {
    renderer.dispose();
    renderer.forceContextLoss();
    renderer.domElement.remove();
    throw error;
  }
  scene.environment = environment.texture;
  scene.environmentIntensity = 0.85;
  scene.add(new THREE.HemisphereLight(0xe2e9f7, 0x53617c, 1.13));
  addLight(scene, 0xfff3e8, 3.25, -5, 7, 6);
  addLight(scene, 0xc2d4f2, 1.15, 8, 2, 1);
  addLight(scene, 0xaebee9, 3.55, 3, 5, -8);
  addLight(scene, 0xc1cce2, 0.46, -4, -3, -1);

  const camera = new THREE.PerspectiveCamera(33, 1, 0.02, 50);
  const aircraft = new THREE.Group();
  scene.add(aircraft);

  let model: THREE.Object3D | null = null;
  let state: StageState = "poster";
  let disposed = false;
  let lostContext = false;
  let visible = true;
  let paused = startPaused;
  let elapsed = startPaused ? 2.5 : 0;
  let rotorTime = 0;
  let renderedAt = 0;
  let previousFrame = 0;
  let frame = 0;
  let cameraDistance = 0;
  const propellers: { part: THREE.Object3D; angle: number }[] = [];

  function draw() {
    if (!model || disposed || lostContext) return;
    const entrance = spring(Math.min(2.5, elapsed));
    const orbitTime = Math.max(0, elapsed - 1.05);
    const orbit =
      0.53 + (1 - entrance) * 0.49 + Math.sin(orbitTime * 0.46) * 0.29;
    const elevation =
      0.3 + (1 - entrance) * 0.16 + Math.sin(orbitTime * 0.39) * 0.035;
    const distance = cameraDistance * (1 + (1 - entrance) * 0.17);
    camera.position.set(
      Math.sin(orbit) * Math.cos(elevation) * distance,
      Math.sin(elevation) * distance - 0.26,
      Math.cos(orbit) * Math.cos(elevation) * distance,
    );
    camera.lookAt(0, -0.26, 0);
    aircraft.position.y =
      (entrance - 1) * 0.38 + Math.sin(orbitTime * 1.35) * 0.075;
    aircraft.rotation.z = Math.sin(orbitTime * 0.83) * 0.035;
    propellers.forEach(({ part, angle }, index) => {
      part.rotation.y = angle + rotorTime * (index % 2 ? 1 : -1);
    });
    renderer.render(scene, camera);
  }

  function tick(now: number) {
    frame = 0;
    if (!visible || paused || lostContext || disposed || !model) return;
    const delta = previousFrame
      ? Math.min((now - previousFrame) / 1000, 0.05)
      : 0;
    previousFrame = now;
    elapsed += delta;
    rotorTime += delta * (5.1 + 10.2 * Math.min(elapsed, 1));
    if (now - renderedAt >= 1000 / 40) {
      draw();
      renderedAt = now;
    }
    startDrawing();
  }

  function startDrawing() {
    if (!frame && visible && !paused && model && !lostContext && !disposed)
      frame = requestAnimationFrame(tick);
  }

  function stopDrawing() {
    cancelAnimationFrame(frame);
    frame = 0;
    previousFrame = 0;
  }

  function resize() {
    if (disposed || lostContext) return;
    const { clientWidth, clientHeight } = host;
    if (!clientWidth || !clientHeight) return;
    renderer.setSize(clientWidth, clientHeight, false);
    camera.aspect = clientWidth / clientHeight;
    camera.updateProjectionMatrix();
    // Fit wide compositions by height and portrait stages by drone wingspan.
    cameraDistance = Math.max(7.35, 13.1 / camera.aspect);
    if (visible) draw();
  }

  function contextLost(event: Event) {
    event.preventDefault();
    lostContext = true;
    stopDrawing();
    state = "poster";
    onState(state);
  }

  renderer.domElement.addEventListener("webglcontextlost", contextLost);
  const observer = new ResizeObserver(resize);
  observer.observe(host);
  resize();

  const manager = new THREE.LoadingManager();
  manager.setURLModifier((path) => decoderAssets[path] ?? path);
  const decoder = new DRACOLoader(manager);
  new GLTFLoader(manager)
    .setDRACOLoader(decoder)
    .loadAsync(modelUrl)
    .then(({ scene: asset }) => {
      if (disposed || lostContext) {
        disposeModel(asset);
        return;
      }
      const bounds = new THREE.Box3().setFromObject(asset);
      const size = bounds.getSize(new THREE.Vector3());
      const center = bounds.getCenter(new THREE.Vector3());
      const scale = 4.8 / Math.max(size.x, size.y, size.z, 0.001);
      asset.scale.setScalar(scale);
      asset.position.copy(center.multiplyScalar(-scale));
      refineStudioMaterials(asset);
      asset.traverse((part) => {
        if (/^PWR_PROP-\w+_Propeller/.test(part.name))
          propellers.push({ part, angle: part.rotation.y });
      });
      model = asset;
      aircraft.add(asset);
      state = "live";
      if (visible) draw();
      onState(state);
      startDrawing();
    })
    .catch(() => {
      if (!disposed) onState("poster");
    })
    .finally(() => decoder.dispose());

  return {
    get state() {
      return state;
    },
    setPaused(value) {
      paused = value;
      if (paused) stopDrawing();
      else startDrawing();
    },
    setVisible(value) {
      visible = value;
      if (visible) {
        draw();
        startDrawing();
      } else stopDrawing();
    },
    dispose() {
      disposed = true;
      stopDrawing();
      observer.disconnect();
      renderer.domElement.removeEventListener("webglcontextlost", contextLost);
      if (model) disposeModel(model);
      environment.dispose();
      renderer.dispose();
      renderer.forceContextLoss();
      renderer.domElement.remove();
    },
  };
}
