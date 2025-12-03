import React from 'react'
import { createRoot } from 'react-dom/client'
import { createInertiaApp } from '@inertiajs/react'

// This finds all your pages in the 'Pages' folder
const pages = import.meta.glob('../Pages/**/*.jsx', { eager: true })

createInertiaApp({
  resolve: name => pages[`../Pages/${name}.jsx`],
  setup({ el, App, props }) {
    createRoot(el).render(<App {...props} />)
  },
})
