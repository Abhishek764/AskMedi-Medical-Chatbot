import { useGSAP } from '@gsap/react'
import gsap from 'gsap'
import { ScrollTrigger } from 'gsap/ScrollTrigger'
import type { RefObject } from 'react'

gsap.registerPlugin(ScrollTrigger, useGSAP)

export { gsap, ScrollTrigger, useGSAP }

/** Query used with gsap.matchMedia so every animation is skipped for reduced-motion users. */
export const MOTION_OK = '(prefers-reduced-motion: no-preference)'

/** One-shot entrance for a freshly mounted element (chat turns, cards). */
export function useEntrance<T extends HTMLElement>(ref: RefObject<T | null>, from: gsap.TweenVars = {}) {
  useGSAP(
    () => {
      const mm = gsap.matchMedia()
      mm.add(MOTION_OK, () => {
        gsap.from(ref.current, {
          y: 10,
          autoAlpha: 0,
          duration: 0.55,
          ease: 'power3.out',
          ...from,
        })
      })
      return () => mm.revert()
    },
    { scope: ref },
  )
}
