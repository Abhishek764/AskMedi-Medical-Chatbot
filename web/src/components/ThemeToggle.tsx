import { Moon, Sun } from 'lucide-react'
import { toggleTheme, useTheme } from '../lib/theme'

/** Sun/moon switch. The sun rises (or sets) from wherever this button sits. */
export function ThemeToggle({ className = '' }: { className?: string }) {
  const theme = useTheme()
  const label = theme === 'dark' ? 'Switch to light theme' : 'Switch to dark theme'
  return (
    <button
      type="button"
      onClick={(e) => {
        const r = e.currentTarget.getBoundingClientRect()
        toggleTheme(r.left + r.width / 2)
      }}
      aria-label={label}
      title={label}
      className={`theme-toggle grid size-10 shrink-0 place-items-center rounded-full text-fg ${className}`}
    >
      {theme === 'dark' ? <Sun className="size-5" aria-hidden /> : <Moon className="size-5" aria-hidden />}
    </button>
  )
}
