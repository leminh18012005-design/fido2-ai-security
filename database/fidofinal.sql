-- 1. Kiểm tra tổng số lượng thông báo của user hiện tại
SELECT count(*) FROM public.notifications WHERE user_id = auth.uid();

-- 2. Xem 10 thông báo mới nhất của user
SELECT * FROM public.notifications 
WHERE user_id = auth.uid() 
ORDER BY created_at DESC 
LIMIT 10;