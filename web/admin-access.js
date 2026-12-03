const legacyAdmins = new Set(['skylon.verified@gmail.com','angelinaskylona@gmail.com']);

export function isLegacyAdmin(user) {
  return legacyAdmins.has((user?.email || '').toLowerCase());
}

export async function readAdminAccess(client,user) {
  if (!user?.id) return {data:false,error:null};
  try {
    // Existing administrators retain their normal gate. New appointments require workspace membership as well.
    return await client.rpc(isLegacyAdmin(user) ? 'is_admin' : 'skylon_dev_allowed');
  } catch (error) {
    return {data:false,error};
  }
}
