# Credits & Licenses — Once Islas Demo

All 3D models, textures, and shaders in this demo are license-clean (**CC0 1.0 Universal** or **MIT**):

1. **Beach Sand PBR Set (`aerial_beach_01`)**
   - **Source**: [Poly Haven — `aerial_beach_01`](https://polyhaven.com/a/aerial_beach_01) by **Rob Tuytel**
   - **License**: [CC0 1.0 Universal (Public Domain)](https://polyhaven.com/license)
   - **Maps Used**: Albedo (`aerial_beach_01_diff_2k.jpg`), OpenGL Normal (`aerial_beach_01_nor_gl_2k.jpg`), Metallic-Roughness (`aerial_beach_01_rough_2k.jpg`).

2. **Ocean Visual Approach & Optics (`ocean.fmat`)**
   - **Inspiration / Optical Reference**: [Poseidon (`owenyuwono/poseidon`)](https://github.com/owenyuwono/poseidon) by **Owen Yuwono**
   - **License**: MIT License
   - **Adaptation**: Ported Poseidon's Jerlov tropical water absorption palette, wave-lip subsurface scattering, Schlick Fresnel reflection curve, and Jacobian folding whitecap foam criteria into a single-pass 8-wave Gerstner `.fmat` shader for `flutter_scene` / Flutter GPU.

3. **3D Models (`vinta.glb`, `nipa_hut.glb`, `wooden_jetty.glb`, `palm_tree.glb`)**
   - **Source**: Procedurally generated for this repository via `tool/generate_assets.dart`.
   - **License**: CC0 1.0 Universal (Public Domain).

4. **Tropical Sky Panorama (`assets/textures/sky_panorama.jpg`)**
   - **Source**: 360° equirectangular sky panorama (2048x1024) generated and processed for Once Islas via `tool/process_sky_panorama.dart`.
   - **License**: CC0 1.0 Universal (Public Domain).

5. **Background Music (`assets/audio/once_islas_bgm.wav`)**
   - **Source**: Upbeat, energetic track supplied by the project owner (30 s loop).
   - **Mix**: Played quietly under the ocean/bird ambience (`once_islas_ambience.wav`) so the waves stay clearly audible.

6. **Inspiration**
   - **Source**: ["Vibe coding an ocean in Flutter with Google Antigravity | Flutter Scene early demo"](https://www.youtube.com/watch?v=ZOFPpvr2t4A) by [bdero](https://www.youtube.com/@bdero).
   - **Use**: The idea and direction for this demo. No footage or assets from the video are included.
