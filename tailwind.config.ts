import type { Config } from 'tailwindcss'
export default { content: ['./app/**/*.{js,ts,jsx,tsx}', './components/**/*.{js,ts,jsx,tsx}'], theme: { extend: { colors: { ink:'#17251e', lime:'#d9ff43', court:'#176b45', cream:'#f7f8f2' } } }, plugins: [] } satisfies Config
