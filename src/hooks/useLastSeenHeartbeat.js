import { useEffect } from 'react'
import { authService } from '../services/authService'

export function useLastSeenHeartbeat(userId, intervalMs = 5 * 60 * 1000) {
  useEffect(() => {
    if (!userId) return
    const timer = setInterval(() => {
      if (document.visibilityState === 'visible') authService.touchLastLogin(userId)
    }, intervalMs)
    return () => clearInterval(timer)
  }, [userId, intervalMs])
}
