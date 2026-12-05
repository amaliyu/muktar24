import { afterEach, beforeEach, expect, it, vi } from 'vitest'
import { act, cleanup, renderHook } from '@testing-library/react'

vi.mock('../services/authService', () => ({ authService: { touchLastLogin: vi.fn() } }))
import { authService } from '../services/authService'
import { useLastSeenHeartbeat } from './useLastSeenHeartbeat'

const fiveMinutes = 5 * 60 * 1000
beforeEach(() => {
  vi.useFakeTimers()
  vi.clearAllMocks()
  vi.spyOn(document, 'visibilityState', 'get').mockReturnValue('visible')
})
afterEach(() => { cleanup(); vi.useRealTimers(); vi.restoreAllMocks() })

it('stamps every five minutes while visible, with no immediate stamp', () => {
  renderHook(() => useLastSeenHeartbeat('user-a'))
  expect(authService.touchLastLogin).not.toHaveBeenCalled()
  act(() => vi.advanceTimersByTime(fiveMinutes - 1))
  expect(authService.touchLastLogin).not.toHaveBeenCalled()
  act(() => vi.advanceTimersByTime(1))
  expect(authService.touchLastLogin).toHaveBeenCalledTimes(1)
  expect(authService.touchLastLogin).toHaveBeenCalledWith('user-a')
  act(() => vi.advanceTimersByTime(fiveMinutes))
  expect(authService.touchLastLogin).toHaveBeenCalledTimes(2)
})
it('skips hidden ticks and resumes when visible', () => {
  const visibility = vi.spyOn(document, 'visibilityState', 'get').mockReturnValue('hidden')
  renderHook(() => useLastSeenHeartbeat('user-a'))
  act(() => vi.advanceTimersByTime(fiveMinutes * 2))
  expect(authService.touchLastLogin).not.toHaveBeenCalled()
  visibility.mockReturnValue('visible')
  act(() => vi.advanceTimersByTime(fiveMinutes))
  expect(authService.touchLastLogin).toHaveBeenCalledWith('user-a')
})
it('stops on unmount', () => {
  const { unmount } = renderHook(() => useLastSeenHeartbeat('user-a'))
  unmount()
  act(() => vi.advanceTimersByTime(fiveMinutes * 2))
  expect(authService.touchLastLogin).not.toHaveBeenCalled()
  expect(vi.getTimerCount()).toBe(0)
})
it('restarts the interval for a new user and clears it on logout', () => {
  const { rerender } = renderHook(({ id }) => useLastSeenHeartbeat(id), { initialProps: { id: 'user-a' } })
  act(() => vi.advanceTimersByTime(fiveMinutes - 1))
  rerender({ id: 'user-b' })
  act(() => vi.advanceTimersByTime(1))
  expect(authService.touchLastLogin).not.toHaveBeenCalled()
  act(() => vi.advanceTimersByTime(fiveMinutes - 1))
  expect(authService.touchLastLogin).toHaveBeenCalledTimes(1)
  expect(authService.touchLastLogin).toHaveBeenCalledWith('user-b')
  rerender({ id: null })
  act(() => vi.advanceTimersByTime(fiveMinutes))
  expect(authService.touchLastLogin).toHaveBeenCalledTimes(1)
  expect(vi.getTimerCount()).toBe(0)
})
it('does not start an interval without a user', () => {
  renderHook(() => useLastSeenHeartbeat(undefined))
  act(() => vi.advanceTimersByTime(fiveMinutes))
  expect(authService.touchLastLogin).not.toHaveBeenCalled()
  expect(vi.getTimerCount()).toBe(0)
})
it('uses a custom interval and cleans up when it changes', () => {
  const { rerender } = renderHook(({ interval }) => useLastSeenHeartbeat('user-a', interval), { initialProps: { interval: 1000 } })
  rerender({ interval: 2000 })
  act(() => vi.advanceTimersByTime(1000))
  expect(authService.touchLastLogin).not.toHaveBeenCalled()
  act(() => vi.advanceTimersByTime(1000))
  expect(authService.touchLastLogin).toHaveBeenCalledTimes(1)
})
