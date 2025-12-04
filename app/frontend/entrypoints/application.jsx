import './application.css'
import React from 'react'
import { createRoot } from 'react-dom/client'
import { createInertiaApp } from '@inertiajs/react'

// This finds all your pages in the 'Pages' folder
const pages = import.meta.glob('./Pages/**/*.jsx', { eager: true })

// Debug: Log what pages were found
console.log('Loaded pages:', Object.keys(pages))

createInertiaApp({
  resolve: name => {
    const pagePath = `./Pages/${name}.jsx`
    console.log('Resolving page:', name, '→', pagePath)

    const page = pages[pagePath]

    if (!page) {
      console.error('Page not found:', pagePath)
      console.error('Available pages:', Object.keys(pages))
      throw new Error(`Page not found: ${pagePath}`)
    }

    return page.default
  },
  setup({ el, App, props }) {
    createRoot(el).render(<App {...props} />)
  },
})
