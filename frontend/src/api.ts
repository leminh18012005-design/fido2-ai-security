import axios from 'axios'

export const api = axios.create({ 
  baseURL: import.meta.env.VITE_API_BASE_URL ?? 'http://localhost:8000',
  withCredentials: true,
})

api.interceptors.request.use((config) => {
  const token = sessionStorage.getItem('session_token')
  if (token) config.headers.Authorization = `Bearer ${token}`
  const language = localStorage.getItem('fidoguard_language')
  if (language === 'vi' || language === 'en') config.headers['Accept-Language'] = language
  return config
})