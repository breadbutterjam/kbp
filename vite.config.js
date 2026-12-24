import { defineConfig } from 'vite';
import { svelte } from '@sveltejs/vite-plugin-svelte';
import { VitePWA } from 'vite-plugin-pwa';

export default defineConfig({
  plugins: [svelte(), VitePWA({
    registerType: 'autoUpdate',
    workbox: { globPatterns: ['**/*.{js,css,html,png,svg,woff2}'] },
    manifest: {
      name: 'KBP', short_name: 'KBP', description: 'Call it before it happens.',
      display: 'standalone', orientation: 'portrait',
      background_color: '#2E2A4F', theme_color: '#2E2A4F',
      icons: [
        { src: 'icon-192.png', sizes: '192x192', type: 'image/png' },
        { src: 'icon-512.png', sizes: '512x512', type: 'image/png' },
        { src: 'icon-512.png', sizes: '512x512', type: 'image/png', purpose: 'maskable' }
      ]
    }
  })]
});
