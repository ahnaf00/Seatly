// Entry point: self-hosted fonts, global styles, Pinia, the router, then mount.
import '@fontsource-variable/fraunces'
import '@fontsource-variable/manrope'
import './styles/tokens.css'
import './styles/base.css'
import './styles/utilities.css'
import './styles/print.css'

import { createApp } from 'vue'
import { createPinia } from 'pinia'
import App from './App.vue'
import router from './router/index.js'

createApp(App).use(createPinia()).use(router).mount('#app')
