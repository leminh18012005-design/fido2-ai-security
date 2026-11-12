export const dashboardDemo = {
  users: 128,
  passkeys: 94,
  devices: 76,
  sessions: 18,
  unreadAlerts: 4,
  risk: [{ name: 'Low', value: 42 }, { name: 'Medium', value: 15 }, { name: 'High', value: 6 }],
  logins: [
    { name: 'Mon', success: 34, failed: 5, blocked: 1 },
    { name: 'Tue', success: 41, failed: 3, blocked: 2 },
    { name: 'Wed', success: 37, failed: 7, blocked: 1 },
    { name: 'Thu', success: 49, failed: 4, blocked: 2 },
    { name: 'Fri', success: 45, failed: 6, blocked: 1 },
    { name: 'Sat', success: 28, failed: 2, blocked: 0 },
    { name: 'Sun', success: 32, failed: 4, blocked: 1 },
  ],
  deviceStates: [{ name: 'Trusted', value: 51 }, { name: 'Untrusted', value: 25 }],
  alertSeverities: [{ name: 'Info', value: 3 }, { name: 'Warning', value: 1 }],
}
