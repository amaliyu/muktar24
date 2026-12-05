import { supabase } from '../lib/supabase'

export const authService = {
  // Best-effort presence stamp: a failure must never interrupt using the app.
  async touchLastLogin(userId) {
    if (!userId) return
    try {
      await supabase.from('user_profiles').update({ last_login: new Date().toISOString() }).eq('id', userId)
    } catch { /* Presence is optional. */ }
  },

  /**
   * Create a user via the admin-create-user Edge Function. Requires the
   * caller to already be the active MD (enforced server-side with the
   * service-role key) — the client never self-registers the new account or
   * writes role/is_active directly.
   */
  async createUser(email, password, fullName, role, staffId = null) {
    const { data, error } = await supabase.functions.invoke('admin-create-user', {
      body: { email, password, full_name: fullName, role, staff_id: staffId },
    })
    if (error) {
      // FunctionsHttpError carries the actual response on .context — read it
      // for the real message (validation error, 403, etc.) instead of a
      // generic "Edge Function returned a non-2xx status code."
      let message = error.message
      if (error.context && typeof error.context.json === 'function') {
        try {
          const body = await error.context.json()
          if (body?.error) message = body.error
        } catch { /* fall back to error.message */ }
      }
      throw new Error(message)
    }
    return data
  },

  /**
   * Fetch all active staff members ordered by name.
   */
  async getStaffList() {
    const { data, error } = await supabase
      .from('staff')
      .select('id, full_name, role, staff_type')
      .eq('employment_status', 'active')
      .order('full_name')
    if (error) throw error
    return data || []
  },

  /**
   * Sign in with email and password.
   * Throws on auth error so callers can catch and display a message.
   */
  async signIn(email, password) {
    const { data, error } = await supabase.auth.signInWithPassword({ email, password })
    if (error) throw error
    return data
  },

  /**
   * Sign the current user out and clear the local session.
   */
  async signOut() {
    const { error } = await supabase.auth.signOut()
    if (error) throw error
  },

  /**
   * Fetch the full profile for a single user, joining the role display name.
   * Returns the profile object or null (if not found).
   */
  async getProfile(userId) {
    const { data, error } = await supabase
      .from('user_profiles')
      .select('*, role_info:role(display_name)')
      .eq('id', userId)
      .single()
    if (error) throw error
    return data
  },

  /**
   * List every user profile ordered by full name, with their role display name.
   */
  async listUsers() {
    const { data, error } = await supabase
      .from('user_profiles')
      .select('*, role_info:role(display_name)')
      .order('full_name')
    if (error) throw error
    return data || []
  },

  /**
   * Update the role for a single user.
   */
  async updateUserRole(id, role) {
    const { error } = await supabase
      .from('user_profiles')
      .update({ role })
      .eq('id', id)
    if (error) throw error
  },

  /**
   * Activate or deactivate a user account without deleting it.
   */
  async toggleUserActive(id, isActive) {
    const { error } = await supabase
      .from('user_profiles')
      .update({ is_active: isActive })
      .eq('id', id)
    if (error) throw error
  },

  /**
   * Send a password reset email to the given address.
   */
  async resetPassword(email) {
    const { error } = await supabase.auth.resetPasswordForEmail(email)
    if (error) throw error
  },

  /**
   * Change the current user's own password (must be logged in).
   */
  async changePassword(newPassword) {
    const { error } = await supabase.auth.updateUser({ password: newPassword })
    if (error) throw error
  },

  // ── Multi-role grants (MD-only writes, enforced by the DB RPCs/RLS) ──

  /** All active (non-revoked, non-expired) role grants across all users. */
  async listActiveGrants() {
    const { data, error } = await supabase
      .from('user_role_grants')
      .select('id, user_id, role, granted_by_name, granted_at, expires_at, reason')
      .is('revoked_at', null)
      .or('expires_at.is.null,expires_at.gt.' + new Date().toISOString())
      .order('expires_at', { ascending: true, nullsFirst: false })
      .order('granted_at', { ascending: false })
    if (error) throw error
    return data || []
  },

  async listMyGrants() {
    const { data: identity, error: identityError } = await supabase.auth.getUser()
    if (identityError) throw identityError
    if (!identity?.user) return []
    const { data, error } = await supabase.from('user_role_grants')
      .select('id, role, expires_at')
      .eq('user_id', identity.user.id)
      .is('revoked_at', null)
      .or('expires_at.is.null,expires_at.gt.' + new Date().toISOString())
      .order('expires_at', { ascending: true, nullsFirst: false })
    if (error) throw error
    return data || []
  },

  async extendGrant(grantId, newDate, note) {
    const { data, error } = await supabase.rpc('extend_role_grant', {
      p_grant_id: grantId,
      p_new_expires_at: newDate + 'T23:59:59+01:00',
      p_note: note || null,
    })
    if (error) throw error
    return data
  },

  async listGrantEvents(grantId) {
    const { data, error } = await supabase.from('role_grant_events')
      .select('id, action, old_expires_at, new_expires_at, actor_name, note, created_at')
      .eq('grant_id', grantId)
      .order('created_at', { ascending: false })
    if (error) throw error
    return data || []
  },

  /** Returns a warning string if the role combo breaks separation of duties, else null. */
  async checkRoleConflict(userId, role) {
    const { data, error } = await supabase.rpc('check_role_conflict', { p_user_id: userId, p_new_role: role })
    if (error) throw error
    return data || null
  },

  /** Grant a role (MD-only). Null expiry → DB default (90 days). */
  async grantRole(userId, role, reason, expiresAt) {
    const { error } = await supabase.rpc('grant_user_role', {
      p_user_id: userId, p_role: role,
      p_reason: reason || null,
      p_expires_at: expiresAt || null,
    })
    if (error) throw error
  },

  /** Revoke an active grant (MD-only). */
  async revokeRole(userId, role) {
    const { error } = await supabase.rpc('revoke_user_role', { p_user_id: userId, p_role: role })
    if (error) throw error
  },
}
