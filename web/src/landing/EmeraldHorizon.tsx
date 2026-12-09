/**
 * ThreeUI's Emerald Horizon ground, run on raw WebGL. The package's own component
 * (EmeraldHorizonBackground) draws this one full-screen quad through three.js (~500 KB); here the same
 * fragment shader runs on a single triangle for a few KB. Same props.
 *
 * The fragment shader below is copied from @designcodeio/threeui
 * (lib-dist/shaders/emerald-horizon/emeraldHorizonShaders.js), which does not export it publicly.
 * MIT License, Copyright (c) 2026 Meng To. Full text: node_modules/@designcodeio/threeui/LICENSE.
 * Modified here: the three colours are uniforms (base, glowA, glowB; the original greens by default).
 *
 * Built to run on a one-core CPU: it draws at half resolution (the picture is a soft glow, so it
 * upscales cleanly), caps at 30 frames a second, pauses off screen and in a hidden tab, and on a
 * machine with two cores or fewer, or with Save-Data on, it paints one still frame and stops.
 */
import { useEffect, useRef } from 'react'

export type EmeraldHorizonProps = {
  speed?: number
  waveScale?: number
  variation?: number
  glow?: number
  vignette?: number
  hue?: number
  base?: [number, number, number]
  glowA?: [number, number, number]
  glowB?: [number, number, number]
}

type Vec3 = [number, number, number]
const GREEN_BASE: Vec3 = [0.0, 0.02, 0.0]
const GREEN_A: Vec3 = [0.05, 0.8, 0.2]
const GREEN_B: Vec3 = [0.0, 1.0, 0.5]

/** Draw at this fraction of CSS pixels: the glow has no fine detail to lose. */
const RENDER_SCALE = 0.5
const FRAME_MS = 1000 / 30

function lowEnd(): boolean {
  const nav = navigator as Navigator & { connection?: { saveData?: boolean } }
  return (nav.hardwareConcurrency ?? 4) <= 2 || nav.connection?.saveData === true
}

const VERTEX = `
attribute vec2 a_pos;
varying vec2 vUv;
void main() {
  vUv = a_pos * 0.5 + 0.5;
  gl_Position = vec4(a_pos, 0.0, 1.0);
}`

const FRAGMENT = `
precision highp float;
uniform float u_time;
uniform vec2 u_resolution;
uniform float u_wave_scale;
uniform float u_variation;
uniform float u_glow;
uniform float u_vignette;
uniform vec3 u_base;
uniform vec3 u_glow1;
uniform vec3 u_glow2;
varying vec2 vUv;
float hash(float n) { return fract(sin(n) * 1e4); }
float noise(float x) {
  float i = floor(x);
  float f = fract(x);
  float u = f * f * (3.0 - 2.0 * f);
  return mix(hash(i), hash(i + 1.0), u);
}
void main() {
  vec2 st = gl_FragCoord.xy / u_resolution.xy;
  float yPos = st.y;
  float wave1 = sin(st.x * 3.0 + u_time * 0.5) * 0.1 * u_wave_scale;
  float wave2 = sin(st.x * 5.0 - u_time * 0.3) * 0.05 * u_wave_scale;
  float combinedWave = wave1 + wave2;
  float intensity = smoothstep(0.4, -0.1, yPos + combinedWave);
  float variation = noise(st.x * 2.0 + u_time * 0.1) * 0.5 + 0.5;
  intensity *= variation * 1.5 * u_variation;
  vec3 color = u_base;
  vec3 glowColor1 = u_glow1;
  vec3 glowColor2 = u_glow2;
  vec3 finalGlow = mix(glowColor1, glowColor2, st.x + sin(u_time*0.2)*0.5);
  color += finalGlow * pow(intensity, 1.5) * 1.2 * u_glow;
  float vignette = mix(1.0, smoothstep(1.2, 0.5, length(st - vec2(0.5, 0.0))), u_vignette);
  color *= vignette;
  gl_FragColor = vec4(color, 1.0);
}`

function compile(gl: WebGLRenderingContext, type: number, source: string) {
  const shader = gl.createShader(type)
  if (!shader) return null
  gl.shaderSource(shader, source)
  gl.compileShader(shader)
  if (!gl.getShaderParameter(shader, gl.COMPILE_STATUS)) {
    gl.deleteShader(shader)
    return null
  }
  return shader
}

export function EmeraldHorizon({
  speed = 1,
  waveScale = 1,
  variation = 1,
  glow = 1,
  vignette = 1,
  hue = 0,
  base = GREEN_BASE,
  glowA = GREEN_A,
  glowB = GREEN_B,
}: EmeraldHorizonProps) {
  const canvasRef = useRef<HTMLCanvasElement>(null)
  const params = useRef({ speed, waveScale, variation, glow, vignette, base, glowA, glowB })
  params.current = { speed, waveScale, variation, glow, vignette, base, glowA, glowB }

  useEffect(() => {
    const canvas = canvasRef.current
    const gl = canvas?.getContext('webgl', { alpha: false, antialias: false, powerPreference: 'low-power' })
    if (!canvas || !gl) return // the host's CSS ground stays as the still fallback

    const vs = compile(gl, gl.VERTEX_SHADER, VERTEX)
    const fs = compile(gl, gl.FRAGMENT_SHADER, FRAGMENT)
    const program = gl.createProgram()
    if (!vs || !fs || !program) return
    gl.attachShader(program, vs)
    gl.attachShader(program, fs)
    gl.linkProgram(program)
    if (!gl.getProgramParameter(program, gl.LINK_STATUS)) return
    gl.useProgram(program)

    // one triangle that covers the whole viewport
    const buffer = gl.createBuffer()
    if (!buffer) return
    gl.bindBuffer(gl.ARRAY_BUFFER, buffer)
    gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW)
    const aPos = gl.getAttribLocation(program, 'a_pos')
    gl.enableVertexAttribArray(aPos)
    gl.vertexAttribPointer(aPos, 2, gl.FLOAT, false, 0, 0)

    // a null location (uniform optimised out) makes gl.uniform* a no-op, per the WebGL spec
    const u = (name: string) => gl.getUniformLocation(program, name)
    const uTime = u('u_time'), uRes = u('u_resolution'), uWave = u('u_wave_scale')
    const uVar = u('u_variation'), uGlow = u('u_glow'), uVig = u('u_vignette')
    const uBase = u('u_base'), uGlow1 = u('u_glow1'), uGlow2 = u('u_glow2')
    const still = lowEnd()

    const resize = () => {
      const dpr = Math.min(window.devicePixelRatio || 1, 2) * RENDER_SCALE
      const { width, height } = canvas.getBoundingClientRect()
      canvas.width = Math.max(1, Math.round(width * dpr))
      canvas.height = Math.max(1, Math.round(height * dpr))
      gl.viewport(0, 0, canvas.width, canvas.height)
      gl.uniform2f(uRes, canvas.width, canvas.height)
    }

    const start = performance.now()
    let frame = 0
    let visible = true
    let last = -Infinity
    const draw = (now: number) => {
      const p = params.current
      if (now - last < FRAME_MS - 1) {
        frame = requestAnimationFrame(draw)
        return
      }
      last = now
      gl.uniform1f(uTime, (now - start) * 1e-3 * p.speed)
      gl.uniform1f(uWave, p.waveScale)
      gl.uniform1f(uVar, p.variation)
      gl.uniform1f(uGlow, p.glow)
      gl.uniform1f(uVig, p.vignette)
      gl.uniform3fv(uBase, p.base)
      gl.uniform3fv(uGlow1, p.glowA)
      gl.uniform3fv(uGlow2, p.glowB)
      gl.drawArrays(gl.TRIANGLES, 0, 3)
      // speed 0 (reduced motion) or a low-end machine paints one still frame and stops
      frame = visible && !document.hidden && p.speed > 0 && !still ? requestAnimationFrame(draw) : 0
    }
    const wake = () => {
      if (!frame) frame = requestAnimationFrame(draw)
    }

    const sizes = new ResizeObserver(() => {
      resize()
      wake()
    })
    const seen = new IntersectionObserver(([entry]) => {
      visible = entry?.isIntersecting ?? true
      if (visible) wake()
      else if (frame) {
        cancelAnimationFrame(frame)
        frame = 0
      }
    })
    const onVisibility = () => !document.hidden && visible && wake()
    sizes.observe(canvas)
    seen.observe(canvas)
    document.addEventListener('visibilitychange', onVisibility)
    resize()
    wake()

    return () => {
      if (frame) cancelAnimationFrame(frame)
      sizes.disconnect()
      seen.disconnect()
      document.removeEventListener('visibilitychange', onVisibility)
      gl.deleteBuffer(buffer)
      gl.deleteProgram(program)
      gl.deleteShader(vs)
      gl.deleteShader(fs)
    }
  }, [])

  return (
    <div className="threeui-background emerald-horizon">
      <canvas ref={canvasRef} style={hue ? { filter: `hue-rotate(${hue}deg)` } : undefined} />
    </div>
  )
}
