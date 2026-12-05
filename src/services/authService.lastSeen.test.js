import { afterEach, beforeEach, expect, it, vi } from 'vitest'
const db = vi.hoisted(() => ({ resolve: null, calls: [] }))
vi.mock('../lib/supabase', async () => {
  const { createSupabaseMock } = await import('../test/supabaseMock')
  const mock = createSupabaseMock((...args) => db.resolve(...args))
  db.calls = mock.calls
  return { supabase: mock.supabase }
})
import { authService } from './authService'
beforeEach(() => { db.calls.length = 0; db.resolve = () => ({ data: null, error: null }); vi.useFakeTimers(); vi.setSystemTime(new Date('2026-12-05T12:00:00Z')) })
afterEach(() => vi.useRealTimers())
it('updates last_login for the supplied id', async () => {
  await authService.touchLastLogin('user-a')
  expect(db.calls).toEqual([{ table: 'user_profiles', ops: [['update', { last_login: '2026-12-05T12:00:00.000Z' }], ['eq', 'id', 'user-a']] }])
})
it.each(['returned', 'thrown'])('ignores a %s error', async kind => {
  db.resolve = () => { if (kind === 'thrown') throw new Error('Offline'); return { error: { message: 'Not allowed' } } }
  await expect(authService.touchLastLogin('user-a')).resolves.toBeUndefined()
})
it.each([null, undefined, ''])('does nothing for empty id %s', async id => {
  await authService.touchLastLogin(id)
  expect(db.calls).toEqual([])
})
