<script lang="ts">
  let { name }: { name: 'theme' | 'arrow-up' | 'key' | 'code' | 'settings' | 'logout' | 'close' | 'reload' | 'validate' | 'save' | 'edit' | 'filter' | 'chevron' | 'wrap' | 'grip' | 'folder' | 'folder-open' | 'upload' | 'lock' } = $props();
  const paths = {
    theme: 'M12 3a9 9 0 1 0 0 18 9 9 0 0 0 0-18',
    'arrow-up': 'M12 20V4m-7 7 7-7 7 7',
    key: 'M15 3a6 6 0 1 1-4 10L3 21H1v-4l8-8a6 6 0 0 1 6-6ZM17 7h.01',
    lock: 'M7 10V7a5 5 0 0 1 10 0v3M5 10h14v11H5zM12 14v3',
    'folder-open': 'M3 10V4h7l2 3h9v3M3 20l-1-10h21l-3 10H3z',
    folder: 'M3 7V4h7l2 3h9v13H3V7z',
    upload: 'M12 16V3m-5 5 5-5 5 5M3 15v6h18v-6',
    grip: 'M8 5h.01M16 5h.01M8 12h.01M16 12h.01M8 19h.01M16 19h.01',
    code: 'm8 5-7 7 7 7M16 5l7 7-7 7',
    wrap: 'M3 6h18M3 12h13a4 4 0 0 1 0 8h-4m3-3-3 3 3 3M3 18h4',
    filter: 'M4 5h16M7 12h10M10 19h4', chevron: 'm6 9 6 6 6-6',
    settings: 'M12 8a4 4 0 1 0 0 8 4 4 0 0 0 0-8M9 3h6l1 3 3 1 2 5-2 5-3 1-1 3H9l-1-3-3-1-2-5 2-5 3-1z',
    logout: 'M10 4H4v16h6M14 8l4 4-4 4M8 12h12',
    close: 'M6 6l12 12M18 6 6 18', reload: 'M20 10a8 8 0 1 0-2 8M20 3v7h-7',
    validate: 'm5 12 4 4L19 6', save: 'M5 3h12l4 4v14H3V3h2m2 0v6h10V3M7 21v-8h10v8',
    edit: 'm4 16-1 5 5-1L21 7l-4-4L4 16m10-10 4 4'
  };
</script>
<svg class="icon" viewBox="0 0 24 24" width="18" height="18" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round" aria-hidden="true"><path d={paths[name]} />{#if name === 'theme'}<path d="M12 3a9 9 0 0 0 0 18z" fill="currentColor" />{/if}</svg>
