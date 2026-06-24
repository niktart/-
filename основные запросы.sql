-- 1. ЗАПРОСЫ ДЛЯ КЛИЕНТОВ (ПОКУПАТЕЛЕЙ)
-- Запрос 1.1: Поиск товаров с фильтрацией и сортировкой
-- Цель: Клиент ищет товары по ключевым словам с фильтрами по цене, рейтингу и наличию.

Что демонстрирует:
Полнотекстовый поиск с ранжированием
Множественные фильтры
Агрегация по продавцам
Вычисляемый рейтинг


WITH search_results AS (
    SELECT 
        p.product_id,
        p.name,
        p.sku,
        p.description,
        c.name AS category_name,
        MIN(o.price) AS min_price,
        MAX(o.price) AS max_price,
        SUM(o.stock_quantity) AS total_stock,
        COALESCE(AVG(r.rating), 0) AS avg_rating,
        COUNT(DISTINCT r.review_id) AS reviews_count,
        COUNT(DISTINCT o.seller_id) AS sellers_count,
        -- Полнотекстовый поиск
        ts_rank(to_tsvector('russian', p.name || ' ' || COALESCE(p.description, '')), 
                plainto_tsquery('russian', 'iPhone смартфон')) AS relevance
    FROM products p
    JOIN categories c ON p.category_id = c.category_id
    LEFT JOIN product_offers o ON p.product_id = o.product_id AND o.is_active = TRUE
    LEFT JOIN reviews r ON p.product_id = r.product_id
    WHERE p.is_active = TRUE
      AND o.is_active = TRUE
      AND (o.price BETWEEN 50000 AND 100000) -- Фильтр по цене
      AND (c.path LIKE '%Электроника%') -- Фильтр по категории
    GROUP BY p.product_id, p.name, p.sku, p.description, c.name
    HAVING SUM(o.stock_quantity) > 0 -- Только в наличии
)
SELECT 
    product_id,
    name,
    sku,
    category_name,
    min_price,
    avg_rating,
    reviews_count,
    sellers_count,
    CASE 
        WHEN avg_rating >= 4.5 THEN 'Отлично'
        WHEN avg_rating >= 4.0 THEN 'Хорошо'
        WHEN avg_rating >= 3.0 THEN 'Средне'
        ELSE 'Плохо'
    END AS rating_label
FROM search_results
WHERE relevance > 0.1 -- Только релевантные результаты
ORDER BY relevance DESC, avg_rating DESC
LIMIT 20;




-- Запрос 1.2: Сравнение предложений от разных продавцов
-- Цель: Клиент сравнивает цены, условия доставки и рейтинги продавцов.

-- Что демонстрирует:
-- Классификация условий доставки
-- Сравнение продавцов


SELECT 
    p.name AS product_name,
    s.company_name,
    s.rating AS seller_rating,
    o.price,
    o.stock_quantity,
    o.delivery_days,
    CASE 
        WHEN o.delivery_days <= 2 THEN '🚀 Быстрая доставка'
        WHEN o.delivery_days <= 5 THEN '📦 Стандартная'
        ELSE '🐢 Долгая доставка'
    END AS delivery_label,
    ROUND(o.price / NULLIF(SUM(oi.quantity) OVER (PARTITION BY o.offer_id), 0), 2) AS popularity_score,
    RANK() OVER (PARTITION BY p.product_id ORDER BY o.price ASC) AS price_rank
FROM products p
JOIN product_offers o ON p.product_id = o.product_id
JOIN sellers s ON o.seller_id = s.seller_id
LEFT JOIN order_items oi ON o.offer_id = oi.offer_id
WHERE p.product_id = 1
  AND o.is_active = TRUE
GROUP BY p.name, s.company_name, s.rating, o.price, o.stock_quantity, o.delivery_days, o.offer_id
ORDER BY o.price ASC;


-- Запрос 1.3: История заказов клиента
-- Цель: Клиент видит все свои заказы с деталями.


SELECT 
    o.order_id,
    o.created_at,
    o.final_amount,
    os.code AS status,
    os.name AS status_name,
    COUNT(oi.item_id) AS items_count,
    SUM(oi.quantity) AS total_quantity,
    STRING_AGG(DISTINCT p.name, ', ' ORDER BY p.name) AS product_names,
    CASE 
        WHEN o.delivery_date IS NOT NULL AND o.delivery_date <= NOW() THEN 'Доставлен'
        WHEN o.delivery_date IS NOT NULL AND o.delivery_date > NOW() THEN 'В пути'
        WHEN os.code = 'DELIVERED' THEN 'Доставлен'
        WHEN os.code = 'CANCELLED' THEN 'Отменен'
        WHEN os.code = 'RETURNED' THEN 'Возвращен'
        ELSE 'В обработке'
    END AS delivery_status,
    EXTRACT(DAY FROM (NOW() - o.created_at)) AS days_since_order
FROM orders o
JOIN order_statuses os ON o.status_id = os.status_id
JOIN order_items oi ON o.order_id = oi.order_id
JOIN products p ON oi.product_id = p.product_id
WHERE o.user_id = 1000
GROUP BY o.order_id, o.created_at, o.final_amount, os.code, os.name, o.delivery_date
ORDER BY o.created_at DESC
LIMIT 10;


-- Запрос 1.4: Отзывы и рейтинги товара
-- Цель: Клиент видит отзывы других покупателей.

-- Что демонстрирует:
-- Классификация рейтингов
-- Подтверждение покупок
-- Подзапрос для полезности отзывов


SELECT 
    r.rating,
    r.comment,
    r.created_at,
    u.full_name AS reviewer_name,
    CASE 
        WHEN r.is_verified THEN 'Подтвержденная покупка'
        ELSE 'ℹ️ Отзыв без подтверждения'
    END AS verified_status,
    CASE 
        WHEN r.rating = 5 THEN 'Отлично'
        WHEN r.rating = 4 THEN 'Хорошо'
        WHEN r.rating = 3 THEN 'Средне'
        WHEN r.rating = 2 THEN 'Плохо'
        ELSE 'Ужасно'
    END AS rating_label,
    -- Сколько людей оценили этот отзыв как полезный 
    (SELECT COUNT(*) FROM review_helpful WHERE review_id = r.review_id) AS helpful_count
FROM reviews r
JOIN users u ON r.user_id = u.user_id
WHERE r.product_id = 1
ORDER BY r.created_at DESC
LIMIT 20;


-- Запрос 1.5: Расчет стоимости корзины с учетом акций
-- Цель: Клиент видит итоговую стоимость корзины с примененными скидками.

-- Что демонстрирует:
-- Применение акций и скидок
-- Оконные функции для итогов
-- Подзапрос для купонов


WITH cart_items AS (
    SELECT 
        sc.cart_id,
        sc.offer_id,
        sc.quantity,
        o.price,
        o.product_id,
        p.name,
        s.company_name,
        -- Проверяем, участвует ли товар в акции
        CASE 
            WHEN pr.promotion_id IS NOT NULL 
                 AND pr.start_date <= NOW() 
                 AND pr.end_date >= NOW() 
            THEN pr.discount_percent
            ELSE 0
        END AS discount_percent,
        -- Применяем скидку
        ROUND(o.price * (1 - COALESCE(pr.discount_percent, 0) / 100.0), 2) AS discounted_price
    FROM shopping_cart sc
    JOIN product_offers o ON sc.offer_id = o.offer_id
    JOIN products p ON o.product_id = p.product_id
    JOIN sellers s ON o.seller_id = s.seller_id
    LEFT JOIN promotion_products pp ON p.product_id = pp.product_id
    LEFT JOIN promotions pr ON pp.promotion_id = pr.promotion_id
    WHERE sc.user_id = 1000
      AND sc.reserved_until > NOW()
)
SELECT 
    name AS product_name,
    company_name AS seller,
    quantity,
    price AS original_price,
    discount_percent,
    discounted_price,
    quantity * discounted_price AS subtotal,
    SUM(quantity * discounted_price) OVER () AS cart_total,
    -- Применяем купон (если есть)
    ROUND(SUM(quantity * discounted_price) OVER () - 
          COALESCE((SELECT discount_amount FROM coupons 
                    WHERE code = 'SUMMER2026' AND valid_until > NOW()), 0), 2) AS final_total
FROM cart_items
ORDER BY company_name, name;


-- 2. ЗАПРОСЫ ДЛЯ ПРОДАВЦОВ (SELLERS)
-- Запрос 2.1: Дашборд продавца
-- Цель: Продавец видит статистику по своим продажам.


WITH seller_stats AS (
    SELECT 
        s.seller_id,
        s.company_name,
        s.rating,
        COUNT(DISTINCT o.order_id) AS total_orders,
        COUNT(DISTINCT oi.offer_id) AS products_sold,
        SUM(oi.quantity) AS total_items_sold,
        SUM(oi.total_price) AS total_revenue,
        AVG(oi.price_snapshot) AS avg_sale_price,
        -- Продажи за последние 30 дней
        SUM(CASE 
            WHEN o.created_at >= NOW() - INTERVAL '30 days' 
            THEN oi.total_price 
            ELSE 0 
        END) AS revenue_last_30_days,
        -- Количество возвратов
        COUNT(DISTINCT CASE 
            WHEN oi.status_id = (SELECT status_id FROM order_statuses WHERE code = 'RETURNED')
            THEN oi.item_id 
        END) AS returns_count
    FROM sellers s
    JOIN order_items oi ON s.seller_id = oi.seller_id
    JOIN orders o ON oi.order_id = o.order_id
    WHERE s.seller_id = 1
      AND o.status_id NOT IN (SELECT status_id FROM order_statuses WHERE code IN ('CANCELLED'))
    GROUP BY s.seller_id, s.company_name, s.rating
)
SELECT 
    *,
    ROUND(revenue_last_30_days / NULLIF(total_revenue, 0) * 100, 2) AS percent_revenue_recent,
    CASE 
        WHEN returns_count > 10 THEN 'Много возвратов'
        WHEN returns_count > 5 THEN 'Среднее качество'
        ELSE '✅ Высокое качество'
    END AS quality_label
FROM seller_stats;


-- Запрос 2.2: Анализ продаж по товарам для продавца
-- Цель: Продавец видит, какие товары продаются лучше.


SELECT 
    p.product_id,
    p.name,
    p.sku,
    o.price,
    o.stock_quantity,
    COALESCE(SUM(oi.quantity), 0) AS total_sold,
    COALESCE(SUM(oi.total_price), 0) AS revenue,
    COALESCE(SUM(oi.quantity) / NULLIF(SUM(SUM(oi.quantity)) OVER (), 0) * 100, 0) AS sales_percent,
    RANK() OVER (ORDER BY COALESCE(SUM(oi.total_price), 0) DESC) AS revenue_rank,
    -- Дней с последней продажи
    EXTRACT(DAY FROM (NOW() - MAX(o.created_at))) AS days_since_last_sale,
    -- Средняя оценка товара
    COALESCE(AVG(r.rating), 0) AS avg_rating
FROM products p
JOIN product_offers o ON p.product_id = o.product_id
LEFT JOIN order_items oi ON o.offer_id = oi.offer_id
LEFT JOIN orders o2 ON oi.order_id = o2.order_id
LEFT JOIN reviews r ON p.product_id = r.product_id
WHERE o.seller_id = 1
  AND o.is_active = TRUE
GROUP BY p.product_id, p.name, p.sku, o.price, o.stock_quantity
ORDER BY revenue DESC;


-- Запрос 2.3: Управление остатками продавца
-- Цель: Продавец видит свои остатки и получает рекомендации по пополнению.


SELECT 
    p.name,
    p.sku,
    o.stock_quantity,
    o.price,
    COALESCE(SUM(oi.quantity), 0) AS sold_last_30_days,
    ROUND(COALESCE(SUM(oi.quantity), 0) / 30.0, 2) AS avg_daily_sales,
    CASE 
        WHEN COALESCE(SUM(oi.quantity), 0) / 30.0 > 0 
        THEN ROUND(o.stock_quantity / (COALESCE(SUM(oi.quantity), 0) / 30.0), 0)
        ELSE NULL
    END AS days_until_out_of_stock,
    CASE 
        WHEN o.stock_quantity < 10 THEN 'КРИТИЧЕСКИЙ'
        WHEN o.stock_quantity < 20 THEN 'НИЗКИЙ'
        ELSE '🟢 НОРМА'
    END AS stock_status,
    -- Рекомендация по закупке
    CASE 
        WHEN COALESCE(SUM(oi.quantity), 0) / 30.0 > 0 
             AND o.stock_quantity < (COALESCE(SUM(oi.quantity), 0) / 30.0 * 14) -- 14 дней запаса
        THEN 'Рекомендуется пополнить'
        ELSE 'Запас достаточен'
    END AS reorder_recommendation
FROM product_offers o
JOIN products p ON o.product_id = p.product_id
LEFT JOIN order_items oi ON o.offer_id = oi.offer_id
LEFT JOIN orders o2 ON oi.order_id = o2.order_id
WHERE o.seller_id = 1
  AND o.is_active = TRUE
  AND o2.created_at >= NOW() - INTERVAL '30 days'
GROUP BY p.name, p.sku, o.stock_quantity, o.price
ORDER BY days_until_out_of_stock ASC NULLS LAST;


-- Запрос 2.4: Отзывы на товары продавца
-- Цель: Продавец мониторит отзывы на свои товары.

-- Что демонстрирует:
-- Мониторинг отзывов
-- Связь с возвратами
-- Фильтрация по рейтингу


SELECT 
    p.name AS product_name,
    r.rating,
    r.comment,
    r.created_at,
    u.full_name AS customer_name,
    -- Проверяем, был ли возврат по этому заказу
    CASE 
        WHEN EXISTS (
            SELECT 1 FROM payments p2 
            WHERE p2.order_id = r.order_id 
              AND p2.status = 'REFUNDED'
        ) THEN '↩️ Возврат'
        ELSE '✅ Без возврата'
    END AS refund_status,
    -- Сколько времени прошло с момента заказа
    EXTRACT(DAY FROM (r.created_at - o.created_at)) AS days_after_purchase
FROM reviews r
JOIN products p ON r.product_id = p.product_id
JOIN product_offers o ON p.product_id = o.product_id
JOIN users u ON r.user_id = u.user_id
JOIN orders o2 ON r.order_id = o2.order_id
WHERE o.seller_id = 1
  AND r.rating <= 3 -- Только негативные и средние отзывы
ORDER BY r.created_at DESC
LIMIT 20;


-- 3. ЗАПРОСЫ ДЛЯ МЕНЕДЖЕРОВ СКЛАДА (WMS)
-- Запрос 3.1: Полная карта склада (Heatmap)
-- Цель: Менеджер видит заполненность всех ячеек.

-- Что демонстрирует:
-- Визуализация склада
-- Группировка товаров в ячейках
-- Классификация заполненности


SELECT 
    z.name AS zone_name,
    c.code AS cell_code,
    c.max_capacity,
    COALESCE(SUM(s.total_quantity), 0) AS current_quantity,
    ROUND(COALESCE(SUM(s.total_quantity), 0)::DECIMAL / c.max_capacity * 100, 2) AS fill_percentage,
    COALESCE(SUM(s.reserved_quantity), 0) AS reserved,
    CASE 
        WHEN ROUND(COALESCE(SUM(s.total_quantity), 0)::DECIMAL / c.max_capacity * 100, 2) >= 90 THEN '🔴 Переполнена'
        WHEN ROUND(COALESCE(SUM(s.total_quantity), 0)::DECIMAL / c.max_capacity * 100, 2) >= 70 THEN '🟡 Заполнена'
        WHEN ROUND(COALESCE(SUM(s.total_quantity), 0)::DECIMAL / c.max_capacity * 100, 2) >= 30 THEN '🟢 Норма'
        ELSE '⚪ Пустая'
    END AS status,
    -- Получаем список товаров в ячейке
    STRING_AGG(p.name || ' (' || s.total_quantity || 'шт)', ', ' ORDER BY p.name) AS products_list
FROM warehouse_zones z
JOIN warehouse_cells c ON z.zone_id = c.zone_id
LEFT JOIN stock s ON c.cell_id = s.cell_id
LEFT JOIN products p ON s.product_id = p.product_id
GROUP BY z.name, c.code, c.max_capacity
ORDER BY z.name, c.code;


-- Запрос 3.2: Оптимальное размещение товара (Pick List)
-- Цель: Для сборки заказа найти оптимальные ячейки.


-- Что демонстрирует:
-- Логика оптимального выбора ячейки
-- Приоритизация зон
-- Проверка доступности


WITH product_cells AS (
    SELECT 
        s.product_id,
        s.cell_id,
        s.total_quantity - s.reserved_quantity AS available,
        c.code AS cell_code,
        z.name AS zone_name,
        -- Приоритет: сначала ближайшие зоны к зоне отгрузки
        CASE 
            WHEN z.name LIKE '%Отгрузка%' THEN 1
            WHEN z.name LIKE '%Сборка%' THEN 2
            ELSE 3
        END AS priority
    FROM stock s
    JOIN warehouse_cells c ON s.cell_id = c.cell_id
    JOIN warehouse_zones z ON c.zone_id = z.zone_id
    WHERE s.product_id = 1
      AND s.total_quantity - s.reserved_quantity > 0
)
SELECT 
    cell_code,
    zone_name,
    available,
    priority,
    -- Оптимальная ячейка для сборки
    CASE 
        WHEN priority = 1 AND available >= 2 THEN '✅ ИДЕАЛЬНО'
        WHEN available >= 2 THEN '✅ Подходит'
        WHEN available > 0 THEN '⚠️ Частично'
        ELSE '❌ Нет в наличии'
    END AS pick_suitability
FROM product_cells
ORDER BY priority, available DESC;


-- Запрос 3.3: Инвентаризация — расхождения
-- Цель: Менеджер видит все расхождения при инвентаризации.


SELECT 
    isess.session_id,
    isess.started_at,
    isess.completed_at,
    u.full_name AS started_by,
    COUNT(ii.item_id) AS items_count,
    COUNT(ii.item_id) FILTER (WHERE ii.discrepancy != 0) AS discrepancies,
    SUM(ABS(ii.discrepancy)) AS total_discrepancy,
    SUM(ii.discrepancy) AS net_discrepancy,
    -- Самые большие расхождения
    STRING_AGG(
        CASE 
            WHEN ABS(ii.discrepancy) > 5 
            THEN p.name || ' (' || ii.discrepancy || 'шт)' 
        END, ', '
    ) AS major_discrepancies
FROM inventory_sessions isess
JOIN inventory_items ii ON isess.session_id = ii.session_id
LEFT JOIN users u ON isess.started_by = u.user_id
LEFT JOIN products p ON ii.product_id = p.product_id
WHERE isess.status = 'COMPLETED'
GROUP BY isess.session_id, isess.started_at, isess.completed_at, u.full_name
ORDER BY isess.completed_at DESC;



-- Запрос 3.4: Полный аудит движения конкретного товара
-- Цель: Трассировка жизненного цикла товара.


SELECT 
    sm.movement_id,
    sm.movement_type,
    sm.quantity,
    sm.old_quantity,
    sm.new_quantity,
    sm.movement_time,
    c.code AS cell_code,
    z.name AS zone_name,
    CASE 
        WHEN sm.movement_type = 'SUPPLY' THEN '📦 Поставка'
        WHEN sm.movement_type = 'RESERVE' THEN '🔒 Резерв'
        WHEN sm.movement_type = 'SHIPMENT' THEN '🚚 Отгрузка'
        WHEN sm.movement_type = 'RETURN' THEN '↩️ Возврат'
        WHEN sm.movement_type = 'INVENTORY' THEN '📊 Инвентаризация'
        WHEN sm.movement_type = 'TRANSFER' THEN '🔄 Перемещение'
    END AS movement_label,
    -- Связь с заказом/поставкой
    CASE 
        WHEN sm.movement_type IN ('RESERVE', 'SHIPMENT', 'RETURN') 
        THEN (SELECT order_id || ' (' || os.code || ')' 
              FROM orders o 
              JOIN order_statuses os ON o.status_id = os.status_id
              WHERE o.order_id = sm.reference_id)
        WHEN sm.movement_type = 'SUPPLY' 
        THEN (SELECT 'Поставка #' || supply_id::TEXT || ' от ' || TO_CHAR(delivery_date, 'DD.MM.YYYY')
              FROM supplies WHERE supply_id = sm.reference_id)
        ELSE NULL
    END AS reference_info
FROM stock_movements sm
LEFT JOIN warehouse_cells c ON sm.cell_id = c.cell_id
LEFT JOIN warehouse_zones z ON c.zone_id = z.zone_id
WHERE sm.product_id = 1
ORDER BY sm.movement_time DESC
LIMIT 50;


-- 4. ЗАПРОСЫ ДЛЯ ФИНАНСОВОГО ОТДЕЛА
-- Запрос 4.1: Ежедневная выручка по способам оплаты
-- Цель: Финансовый анализ по дням и способам оплаты.


SELECT 
    DATE(o.created_at) AS day,
    pm.name AS payment_method,
    COUNT(DISTINCT o.order_id) AS orders_count,
    SUM(o.final_amount) AS revenue,
    AVG(o.final_amount) AS avg_order_value,
    SUM(p.amount) AS collected,
    COUNT(p.payment_id) FILTER (WHERE p.status = 'FAILED') AS failed_payments,
    -- Доля в общей выручке за день
    ROUND(SUM(o.final_amount) / SUM(SUM(o.final_amount)) OVER (PARTITION BY DATE(o.created_at)) * 100, 2) AS daily_share
FROM orders o
JOIN payment_methods pm ON o.payment_method_id = pm.method_id
JOIN payments p ON o.order_id = p.order_id
WHERE o.created_at >= NOW() - INTERVAL '30 days'
  AND o.status_id NOT IN (SELECT status_id FROM order_statuses WHERE code = 'CANCELLED')
GROUP BY DATE(o.created_at), pm.name
ORDER BY day DESC, revenue DESC;

-- Запрос 4.2: Топ продавцов по прибыли (с учетом комиссии)
-- Цель: Финансовый анализ эффективности продавцов.


SELECT 
    s.company_name,
    s.rating,
    COUNT(DISTINCT o.order_id) AS orders,
    SUM(oi.total_price) AS gross_revenue,
    -- Комиссия маркетплейса (например, 15%)
    ROUND(SUM(oi.total_price) * 0.15, 2) AS marketplace_fee,
    -- Закупочная цена (гипотетически из supplies)
    COALESCE(SUM(si.purchase_price * oi.quantity), 0) AS cost_of_goods,
    ROUND(SUM(oi.total_price) - SUM(oi.total_price) * 0.15 - COALESCE(SUM(si.purchase_price * oi.quantity), 0), 2) AS net_profit,
    ROUND((SUM(oi.total_price) - SUM(oi.total_price) * 0.15 - COALESCE(SUM(si.purchase_price * oi.quantity), 0)) / NULLIF(SUM(oi.total_price), 0) * 100, 2) AS profit_margin,
    RANK() OVER (ORDER BY ROUND(SUM(oi.total_price) - SUM(oi.total_price) * 0.15 - COALESCE(SUM(si.purchase_price * oi.quantity), 0), 2) DESC) AS profit_rank
FROM sellers s
JOIN order_items oi ON s.seller_id = oi.seller_id
JOIN orders o ON oi.order_id = o.order_id
LEFT JOIN supply_items si ON oi.product_id = si.product_id
GROUP BY s.company_name, s.rating
ORDER BY net_profit DESC;


-- Запрос 4.3: Анализ использования промокодов
-- Цель: Оценка эффективности маркетинговых акций.


SELECT 
    c.code,
    c.discount_amount,
    c.valid_until,
    COUNT(DISTINCT uc.user_id) AS users_used,
    COUNT(DISTINCT uc.order_id) AS orders_with_coupon,
    SUM(o.final_amount) AS revenue_with_coupon,
    SUM(o.total_amount) AS revenue_without_coupon,
    SUM(c.discount_amount) AS total_discount_given,
    ROUND(SUM(c.discount_amount) / NULLIF(SUM(o.total_amount), 0) * 100, 2) AS discount_percentage,
    -- Сколько новых клиентов привлек купон
    COUNT(DISTINCT CASE 
        WHEN u.created_at >= NOW() - INTERVAL '30 days' 
        THEN uc.user_id 
    END) AS new_customers
FROM coupons c
JOIN user_coupons uc ON c.coupon_id = uc.coupon_id
JOIN orders o ON uc.order_id = o.order_id
JOIN users u ON uc.user_id = u.user_id
WHERE c.valid_until >= NOW() - INTERVAL '90 days'
GROUP BY c.code, c.discount_amount, c.valid_until
ORDER BY total_discount_given DESC;


-- 5. ЗАПРОСЫ ДЛЯ АДМИНИСТРАТОРОВ И АНАЛИТИКОВ
-- Запрос 5.1: Полный аналитический дашборд
-- Цель: Сводка всех ключевых метрик системы.


WITH metrics AS (
    SELECT 
        -- Общие метрики
        (SELECT COUNT(*) FROM users WHERE is_active = TRUE) AS total_users,
        (SELECT COUNT(*) FROM sellers WHERE is_active = TRUE) AS total_sellers,
        (SELECT COUNT(*) FROM products WHERE is_active = TRUE) AS total_products,
        (SELECT COUNT(*) FROM orders) AS total_orders,
        (SELECT COUNT(*) FROM orders WHERE created_at >= NOW() - INTERVAL '1 day') AS orders_today,
        
        -- Финансовые метрики
        (SELECT COALESCE(SUM(final_amount), 0) FROM orders 
         WHERE created_at >= NOW() - INTERVAL '30 days') AS revenue_30d,
        (SELECT COALESCE(SUM(final_amount), 0) FROM orders 
         WHERE created_at >= NOW() - INTERVAL '1 day') AS revenue_today,
        (SELECT COALESCE(AVG(final_amount), 0) FROM orders 
         WHERE created_at >= NOW() - INTERVAL '30 days') AS avg_order_value,
        
        -- Складские метрики
        (SELECT COALESCE(SUM(total_quantity), 0) FROM stock) AS total_stock_items,
        (SELECT COALESCE(SUM(reserved_quantity), 0) FROM stock) AS total_reserved,
        (SELECT COALESCE(SUM(total_quantity - reserved_quantity), 0) FROM stock) AS total_available,
        
        -- Метрики возвратов
        (SELECT COUNT(*) FROM payments WHERE status = 'REFUNDED' 
         AND refund_date >= NOW() - INTERVAL '30 days') AS refunds_30d,
        (SELECT COALESCE(SUM(amount), 0) FROM payments WHERE status = 'REFUNDED' 
         AND refund_date >= NOW() - INTERVAL '30 days') AS refund_amount_30d
)
SELECT 
    *,
    ROUND(refund_amount_30d / NULLIF(revenue_30d, 0) * 100, 2) AS refund_rate,
    ROUND((total_stock_items - total_reserved) / NULLIF(total_stock_items, 0) * 100, 2) AS available_percent,
    -- Прогноз на сегодня
    ROUND(revenue_today / NULLIF(revenue_30d, 0) * 30 * 100, 2) AS daily_run_rate
FROM metrics;

-- Запрос 5.2: Анализ эффективности зон склада
-- Цель: Оптимизация размещения товаров на складе.


WITH zone_metrics AS (
    SELECT 
        z.zone_id,
        z.name,
        COUNT(DISTINCT c.cell_id) AS cells,
        COALESCE(SUM(s.total_quantity), 0) AS items_stored,
        COALESCE(SUM(s.reserved_quantity), 0) AS items_reserved,
        -- Популярность зоны по отгрузкам
        COUNT(DISTINCT sm.reference_id) FILTER (WHERE sm.movement_type = 'SHIPMENT') AS shipments,
        -- Средняя оборачиваемость
        EXTRACT(DAY FROM (NOW() - MIN(sm.movement_time))) AS days_since_last_shipment
    FROM warehouse_zones z
    JOIN warehouse_cells c ON z.zone_id = c.zone_id
    LEFT JOIN stock s ON c.cell_id = s.cell_id
    LEFT JOIN stock_movements sm ON c.cell_id = sm.cell_id
    GROUP BY z.zone_id, z.name
)
SELECT 
    name,
    cells,
    items_stored,
    items_reserved,
    shipments,
    ROUND(items_stored::DECIMAL / NULLIF(cells, 0), 2) AS items_per_cell,
    CASE 
        WHEN shipments >= 100 THEN '🔥 Высокая активность'
        WHEN shipments >= 50 THEN '⚡ Средняя активность'
        ELSE '❄️ Низкая активность'
    END AS activity_level,
    -- Рекомендация
    CASE 
        WHEN items_stored / NULLIF(cells, 0) < 10 AND shipments > 50 THEN '⚠️ Рассмотреть расширение'
        WHEN items_stored / NULLIF(cells, 0) > 80 AND shipments < 10 THEN '📦 Снизить запас'
        ELSE '✅ Оптимально'
    END AS recommendation
FROM zone_metrics
ORDER BY shipments DESC;

-- Запрос 5.3: Мониторинг долгих заказов (SLA)
-- Цель: Выявление заказов, которые обрабатываются дольше нормы.


WITH order_timeline AS (
    SELECT 
        o.order_id,
        o.created_at,
        o.delivery_date,
        -- Время в каждом статусе
        MAX(CASE WHEN s.code = 'NEW' THEN l.changed_at END) AS new_time,
        MAX(CASE WHEN s.code = 'PAID' THEN l.changed_at END) AS paid_time,
        MAX(CASE WHEN s.code = 'PROCESSING' THEN l.changed_at END) AS processing_time,
        MAX(CASE WHEN s.code = 'SHIPPED' THEN l.changed_at END) AS shipped_time,
        MAX(CASE WHEN s.code = 'DELIVERED' THEN l.changed_at END) AS delivered_time,
        -- Текущий статус
        s.code AS current_status
    FROM orders o
    JOIN order_status_log l ON o.order_id = l.order_id
    JOIN order_statuses s ON l.status_id = s.status_id
    WHERE o.created_at >= NOW() - INTERVAL '7 days'
    GROUP BY o.order_id, o.created_at, o.delivery_date, s.code
)
SELECT 
    order_id,
    created_at,
    current_status,
    -- Время от создания до оплаты
    EXTRACT(HOUR FROM (paid_time - new_time)) AS hours_to_pay,
    -- Время от оплаты до отгрузки
    EXTRACT(HOUR FROM (shipped_time - paid_time)) AS hours_to_ship,
    -- Общее время
    EXTRACT(HOUR FROM (NOW() - created_at)) AS total_hours,
    -- Флаг просрочки
    CASE 
        WHEN current_status NOT IN ('DELIVERED', 'CANCELLED', 'RETURNED')
             AND EXTRACT(HOUR FROM (NOW() - created_at)) > 48
        THEN '🚨 ПРОСРОЧЕН'
        WHEN current_status = 'PROCESSING' 
             AND EXTRACT(HOUR FROM (NOW() - created_at)) > 24
        THEN '⚠️ Задерживается'
        ELSE '✅ В норме'
    END AS sla_status
FROM order_timeline
WHERE current_status NOT IN ('DELIVERED', 'CANCELLED', 'RETURNED')
ORDER BY EXTRACT(HOUR FROM (NOW() - created_at)) DESC;


-- 6. ЗАПРОСЫ ДЛЯ СИСТЕМЫ (АВТОМАТИЧЕСКИЕ)
-- Запрос 6.1: Автоматическое снятие просроченных резервов
-- Цель: Снять резервы, которые превысили время ожидания.


-- Обновляем резервы, которые истекли
WITH expired_reservations AS (
    SELECT 
        sc.user_id,
        sc.offer_id,
        sc.product_id,
        sc.quantity,
        sc.reserved_until
    FROM shopping_cart sc
    WHERE sc.reserved_until < NOW()
)
UPDATE stock s
SET reserved_quantity = GREATEST(reserved_quantity - (
    SELECT SUM(er.quantity)
    FROM expired_reservations er
    WHERE er.product_id = s.product_id
), 0),
last_updated = NOW()
WHERE s.product_id IN (SELECT product_id FROM expired_reservations);

-- Логируем снятие резервов
INSERT INTO stock_movements (product_id, movement_type, quantity, comment, movement_time)
SELECT 
    product_id,
    'RESERVE_RELEASE',
    -quantity,
    'Автоматическое снятие просроченного резерва',
    NOW()
FROM expired_reservations;

-- Очищаем корзину
DELETE FROM shopping_cart WHERE reserved_until < NOW();


-- Запрос 6.2: Генерация предложений по закупке
-- Цель: Автоматическое формирование заказов поставщикам.


WITH stock_analysis AS (
    SELECT 
        p.product_id,
        p.name,
        p.sku,
        s.supplier_id,
        wb.available_stock,
        p.reorder_level,
        -- Прогноз продаж на основе последних 30 дней
        COALESCE(AVG(oi.quantity), 0) * 30 AS projected_monthly_demand,
        -- Текущая закупочная цена
        (SELECT purchase_price FROM supply_items 
         WHERE product_id = p.product_id 
         ORDER BY supply_item_id DESC LIMIT 1) AS last_purchase_price
    FROM products p
    JOIN v_warehouse_balance wb ON p.product_id = wb.product_id
    LEFT JOIN suppliers s ON p.supplier_id = s.supplier_id
    LEFT JOIN order_items oi ON p.product_id = oi.product_id
    LEFT JOIN orders o ON oi.order_id = o.order_id
    WHERE o.created_at >= NOW() - INTERVAL '30 days'
       OR o.created_at IS NULL
    GROUP BY p.product_id, p.name, p.sku, s.supplier_id, wb.available_stock, p.reorder_level
)
SELECT 
    product_id,
    name,
    sku,
    supplier_id,
    available_stock,
    reorder_level,
    projected_monthly_demand,
    last_purchase_price,
    -- Рекомендуемое количество к закупке
    GREATEST(reorder_level - available_stock, projected_monthly_demand * 0.2) AS recommended_order,
    -- Приоритет закупки
    CASE 
        WHEN available_stock < reorder_level THEN 'HIGH'
        WHEN projected_monthly_demand > available_stock THEN 'MEDIUM'
        ELSE 'LOW'
    END AS priority,
    -- Сумма закупки
    GREATEST(reorder_level - available_stock, projected_monthly_demand * 0.2) * last_purchase_price AS total_cost
FROM stock_analysis
WHERE available_stock < reorder_level 
   OR projected_monthly_demand > available_stock
ORDER BY priority, (reorder_level - available_stock) DESC;


-- Запрос 6.3: Проверка целостности данных (Quality Check)
-- Цель: Выявление аномалий и ошибок в данных.

-- Что демонстрирует:
-- Автоматический контроль качества данных
-- Обнаружение аномалий
-- Мониторинг целостности


WITH data_quality_checks AS (
    -- 1. Проверка отрицательных остатков
    SELECT 'negative_stock' AS check_name, 
           COUNT(*) AS issue_count,
           STRING_AGG('product ' || product_id || ': ' || total_quantity, ', ') AS details
    FROM stock
    WHERE total_quantity < 0
    UNION ALL
    
    -- 2. Проверка резерва > остатка
    SELECT 'reserved_exceeds_total',
           COUNT(*),
           STRING_AGG('product ' || product_id || ': total=' || total_quantity || ', reserved=' || reserved_quantity, ', ')
    FROM stock
    WHERE reserved_quantity > total_quantity
    UNION ALL
    
    -- 3. Заказы без позиций
    SELECT 'orders_without_items',
           COUNT(*),
           STRING_AGG('order #' || order_id, ', ')
    FROM orders o
    WHERE NOT EXISTS (SELECT 1 FROM order_items WHERE order_id = o.order_id)
    UNION ALL
    
    -- 4. Цены без актуальной записи
    SELECT 'products_without_price',
           COUNT(*),
           STRING_AGG('product ' || product_id || ': ' || name, ', ')
    FROM products p
    WHERE NOT EXISTS (SELECT 1 FROM product_prices WHERE product_id = p.product_id AND is_current = TRUE)
    UNION ALL
    
    -- 5. Отзывы без заказа (неподтвержденные)
    SELECT 'unverified_reviews',
           COUNT(*),
           STRING_AGG('review #' || review_id || ' (product ' || product_id || ')', ', ')
    FROM reviews
    WHERE is_verified = FALSE
      AND order_id IS NULL
)
SELECT 
    check_name,
    issue_count,
    CASE 
        WHEN issue_count = 0 THEN '✅ OK'
        WHEN issue_count <= 5 THEN '⚠️ Внимание'
        ELSE '❌ КРИТИЧЕСКАЯ'
    END AS status,
    details
FROM data_quality_checks
WHERE issue_count > 0
ORDER BY issue_count DESC;


-- Запрос 6.4: Обновление материализованных представлений
-- Цель: Обновить все материализованные представления.


-- Обновление всех MV
REFRESH MATERIALIZED VIEW CONCURRENTLY v_warehouse_balance;
REFRESH MATERIALIZED VIEW CONCURRENTLY v_seller_offers;
REFRESH MATERIALIZED VIEW CONCURRENTLY v_low_stock_alerts;

-- Проверка времени обновления
SELECT 
    schemaname,
    matviewname,
    pg_size_pretty(pg_total_relation_size(schemaname||'.'||matviewname)) AS size,
    -- Время последнего обновления (гипотетически)
    (SELECT MAX(action_time) FROM audit_log 
     WHERE table_name = matviewname) AS last_refresh
FROM pg_matviews
WHERE matviewname LIKE 'v_%'
ORDER BY matviewname;


-- 7. ЗАПРОСЫ С ИСПОЛЬЗОВАНИЕМ JSON
-- Запрос 7.1: Анализ адресов доставки из JSON
-- Цель: Анализ популярных регионов доставки.

-- Что демонстрирует:
-- Логистический анализ
-- Популярные регионы


SELECT 
    -- Извлекаем город из JSON адреса
    addresses->>'city' AS city,
    COUNT(DISTINCT user_id) AS users_count,
    COUNT(DISTINCT order_id) AS orders_count,
    SUM(o.final_amount) AS revenue,
    ROUND(AVG(o.final_amount), 2) AS avg_order_value,
    RANK() OVER (ORDER BY SUM(o.final_amount) DESC) AS revenue_rank
FROM users u
CROSS JOIN LATERAL json_array_elements(u.addresses) AS addresses
JOIN orders o ON u.user_id = o.user_id
WHERE addresses->>'city' IS NOT NULL
  AND o.created_at >= NOW() - INTERVAL '90 days'
GROUP BY city
ORDER BY revenue DESC
LIMIT 10;


-- Запрос 7.2: Анализ корзин (JSON)
-- Цель: Анализ популярных комбинаций товаров.


SELECT 
    json_array_elements(p_cart_items)->>'offer_id' AS offer_id,
    COUNT(*) AS cart_count,
    SUM((json_array_elements(p_cart_items)->>'quantity')::INT) AS total_quantity,
    -- Среднее количество в корзине
    AVG((json_array_elements(p_cart_items)->>'quantity')::INT) AS avg_quantity
FROM (
    SELECT p_cart_items::JSON AS p_cart_items
    FROM orders
    WHERE p_cart_items IS NOT NULL
) t
GROUP BY offer_id
ORDER BY cart_count DESC
LIMIT 10;
