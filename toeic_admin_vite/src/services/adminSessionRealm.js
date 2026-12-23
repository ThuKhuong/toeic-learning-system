// A token saved for another backend must not identify an account in this environment.
export function alignAdminSession(storage, apiUrl) {
  if (storage.getItem('adminApiRealm') === apiUrl) return;
  storage.removeItem('adminToken');
  storage.removeItem('adminUser');
  storage.setItem('adminApiRealm', apiUrl);
}
