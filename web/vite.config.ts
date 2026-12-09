import tailwindcss from '@tailwindcss/vite'
import react from '@vitejs/plugin-react'
import { fileURLToPath } from 'node:url'
import type { Plugin } from 'vite'
import { defineConfig } from 'vitest/config'

/**
 * Two front doors. "/" is the landing page (index.html: static markup, its design kit in public/assets,
 * plus small React islands for the ThreeUI shader grounds). Every other page is the React app in
 * app.html, so the dev server sends app routes (/login, /chat/123, ...) there, the way vercel.json
 * does in production.
 */
function landingAndApp(): Plugin {
  return {
    name: 'askmedi-landing-and-app',
    configureServer(server) {
      server.middlewares.use((req, _res, next) => {
        const path = (req.url ?? '/').split('?')[0]
        const isFile = /\.[a-z0-9]+$/i.test(path)
        const isInternal = /^\/(@|src\/|node_modules\/|v1\/|healthz|readyz)/.test(path)
        if (path === '/') req.url = '/index.html'
        else if (!isFile && !isInternal) req.url = '/app.html'
        next()
      })
    },
  }
}

// The dev server proxies /v1 to the FastAPI backend, so the browser sees one origin and the
// httpOnly refresh cookie (path /v1/auth) works without CORS. In production, route /v1 to the
// API on the same domain (Cloudflare or the hosting provider's rewrites).
export default defineConfig({
  appType: 'mpa',
  plugins: [landingAndApp(), react(), tailwindcss()],
  build: {
    // The landing's kit lives in public/assets; the app's hashed files go to their own folder.
    assetsDir: 'bundle',
    rollupOptions: {
      input: {
        main: fileURLToPath(new URL('./index.html', import.meta.url)),
        app: fileURLToPath(new URL('./app.html', import.meta.url)),
      },
    },
  },
  server: {
    port: 5173,
    proxy: {
      '/v1': { target: process.env.ASKMEDI_API ?? 'http://localhost:8000', changeOrigin: true },
      // the warm-up ping (src/lib/warm.ts), as vercel.json rewrites it in production
      '/healthz': { target: process.env.ASKMEDI_API ?? 'http://localhost:8000', changeOrigin: true },
    },
  },
  test: {
    environment: 'jsdom',
    setupFiles: ['./src/test/setup.ts'],
    // only the app's own tests: never the design-check browser profiles, screenshots or the landing kit
    include: ['src/**/*.test.{ts,tsx}'],
  },
})
