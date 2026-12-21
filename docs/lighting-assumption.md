# Lighting assumption — no Art Bible exists

The coordinator brief referenced an Art Bible lighting rig, but no
Art Bible exists in this repository. The values below were invented
for issue #1 to match the brief's description only; they are **not**
Bible-faithful and must be reconciled when an Art Bible lands.

- Ceiling: three `OmniLight3D` fixtures at x = -3, 0, 3 m, y = 2.8 m,
  warm colour `(1.0, 0.82, 0.6)`, energy 1.5, range 7 m, no shadows,
  plus emissive warm housings.
- Window: one `DirectionalLight3D` from the north window, cool colour
  `(0.75, 0.85, 1.0)`, energy 1.0, shadows enabled, through a
  2.0 x 1.4 m opening in the north wall; emissive cool window glass.
- Ambient: warm-grey colour ambient at energy 0.35 over a dark
  background, so unlit corners read as interior shadow.

Renderer: Compatibility (`gl_compatibility`) for headless/CI
stability. Revisit renderer and light values against the Art Bible
when it is added; keep fixture/window placement unless the Bible
says otherwise.
