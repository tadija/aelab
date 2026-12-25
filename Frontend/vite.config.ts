import { defineConfig } from 'vite';
import { svelte } from '@sveltejs/vite-plugin-svelte';

const port = process.env.AELAB_PORT || '2108';

export default defineConfig({
  base: './',
  plugins: [svelte()],
  server: {
    proxy: {
      '/api': `http://localhost:${port}`,
      '/ws': { target: `ws://localhost:${port}`, ws: true },
    },
  },
});
