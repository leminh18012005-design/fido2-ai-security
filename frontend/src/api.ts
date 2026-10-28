import axios from 'axios'

export const api = axios.create({ 
  baseURL: import.meta.env.VITE_API_URL ?? 'https://fido2-ai-security.onrender.com',
  withCredentials: true,
})

api.interceptors.request.use((config) => {
  const token = sessionStorage.getItem('session_token')
  if (token) config.headers.Authorization = `Bearer ${token}`
  return config
})