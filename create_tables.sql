-- Таблица 1: users


CREATE TABLE users (
    user_id BIGINT PRIMARY KEY,
    email VARCHAR(100) UNIQUE NOT NULL,
    phone VARCHAR(20),
    full_name VARCHAR(200) NOT NULL,
    addresses JSON, -- Множество адресов в JSON
    credit_limit DECIMAL(12,2) DEFAULT 0,
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT NOW()
);


-- Таблица 2: audit_log (Журнал аудита)

CREATE TABLE audit_log (
    log_id BIGINT PRIMARY KEY,
    user_id BIGINT REFERENCES users(user_id),
    action_type VARCHAR(50) NOT NULL, -- INSERT, UPDATE, DELETE
    table_name VARCHAR(50) NOT NULL,
    entity_id BIGINT NOT NULL,
    old_data JSON,
    new_data JSON,
    action_time TIMESTAMP DEFAULT NOW()
);


-- Таблица 3: categories (Древовидная структура)

CREATE TABLE categories (
    category_id INT PRIMARY KEY,
    parent_id INT REFERENCES categories(category_id),
    name VARCHAR(100) NOT NULL,
    path VARCHAR(500) -- Материализованный путь (например: "Электроника/Ноутбуки")
);


-- Таблица 4: products

CREATE TABLE products (
    product_id BIGINT PRIMARY KEY,
    category_id INT REFERENCES categories(category_id),
    sku VARCHAR(50) UNIQUE NOT NULL,
    name VARCHAR(200) NOT NULL,
    description TEXT,
    weight_kg DECIMAL(8,3),
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT NOW()
);


-- Таблица 5: product_prices (История цен товара)

CREATE TABLE product_prices (
    price_id BIGINT PRIMARY KEY,
    product_id BIGINT REFERENCES products(product_id),
    price DECIMAL(12,2) NOT NULL,
    valid_from TIMESTAMP DEFAULT NOW(),
    valid_to TIMESTAMP,
    is_current BOOLEAN DEFAULT FALSE
);


-- Таблица 6: sellers

CREATE TABLE sellers (
    seller_id BIGINT PRIMARY KEY,
    company_name VARCHAR(200) NOT NULL,
    contact_person VARCHAR(100),
    phone VARCHAR(20),
    email VARCHAR(100),
    rating DECIMAL(3,2) DEFAULT 0,
    registration_date TIMESTAMP DEFAULT NOW(),
    is_active BOOLEAN DEFAULT TRUE
);


-- Таблица 7: product_offers (Предложения от продавцов)

CREATE TABLE product_offers (
    offer_id BIGINT PRIMARY KEY,
    seller_id BIGINT REFERENCES sellers(seller_id),
    product_id BIGINT REFERENCES products(product_id),
    price DECIMAL(12,2) NOT NULL,
    stock_quantity INT NOT NULL DEFAULT 0,
    delivery_days INT NOT NULL DEFAULT 3,
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT NOW(),
    updated_at TIMESTAMP DEFAULT NOW(),
    UNIQUE(seller_id, product_id) -- Один продавец - одно предложение на товар
);



-- Таблица 8: suppliers 

CREATE TABLE suppliers (
    supplier_id INT PRIMARY KEY,
    name VARCHAR(200) NOT NULL,
    contact_person VARCHAR(100),
    phone VARCHAR(20),
    email VARCHAR(100),
    delivery_days INT DEFAULT 5,
    rating DECIMAL(3,2) DEFAULT 0
);


-- Таблица 9: supplies

CREATE TABLE supplies (
    supply_id BIGINT PRIMARY KEY,
    supplier_id INT REFERENCES suppliers(supplier_id),
    user_id BIGINT REFERENCES users(user_id), -- Кто принял
    delivery_date TIMESTAMP DEFAULT NOW(),
    invoice_number VARCHAR(50) UNIQUE,
    total_amount DECIMAL(12,2),
    status VARCHAR(20) DEFAULT 'RECEIVED' -- RECEIVED, PARTIAL, RETURNED
);


-- Таблица 10: supply_items (Позиции поставки)

CREATE TABLE supply_items (
    supply_item_id BIGINT PRIMARY KEY,
    supply_id BIGINT REFERENCES supplies(supply_id),
    product_id BIGINT REFERENCES products(product_id),
    quantity INT NOT NULL,
    purchase_price DECIMAL(12,2) NOT NULL,
    cell_id BIGINT REFERENCES warehouse_cells(cell_id) -- Куда разместили
);


-- Таблица 11: warehouse_zones

CREATE TABLE warehouse_zones (
    zone_id INT PRIMARY KEY,
    name VARCHAR(50) NOT NULL,
    description VARCHAR(200)
);


-- Таблица 12: warehouse_cells (Ячейки хранения)

CREATE TABLE warehouse_cells (
    cell_id BIGINT PRIMARY KEY,
    zone_id INT REFERENCES warehouse_zones(zone_id),
    code VARCHAR(20) UNIQUE NOT NULL, -- "A1-05"
    max_capacity INT DEFAULT 100,
    cell_type VARCHAR(20) DEFAULT 'STANDARD' -- STANDARD, PALLET, SMALL, RETURN, DEFECT
);


-- Таблица 13: stock (Остатки по ячейкам)

CREATE TABLE stock (
    stock_id BIGINT PRIMARY KEY,
    product_id BIGINT REFERENCES products(product_id),
    cell_id BIGINT REFERENCES warehouse_cells(cell_id),
    total_quantity INT NOT NULL DEFAULT 0,
    reserved_quantity INT NOT NULL DEFAULT 0,
    last_updated TIMESTAMP DEFAULT NOW(),
    UNIQUE(product_id, cell_id),
    CHECK (total_quantity >= 0),
    CHECK (reserved_quantity >= 0),
    CHECK (total_quantity >= reserved_quantity)
);


-- Таблица 14: stock_movements (Журнал движений товара)

CREATE TABLE stock_movements (
    movement_id BIGINT PRIMARY KEY,
    product_id BIGINT REFERENCES products(product_id),
    cell_id BIGINT REFERENCES warehouse_cells(cell_id),
    movement_type VARCHAR(30) NOT NULL, -- SUPPLY, RESERVE, SHIPMENT, RETURN, INVENTORY, TRANSFER
    quantity INT NOT NULL,
    old_quantity INT, -- Было до изменения
    new_quantity INT, -- Стало после изменения
    movement_time TIMESTAMP DEFAULT NOW(),
    reference_id BIGINT, -- ID связанного документа (order_id, supply_id, etc.)
    comment TEXT
);


-- Таблица 15: inventory_sessions (Инвентаризация)

CREATE TABLE inventory_sessions (
    session_id BIGINT PRIMARY KEY,
    started_by BIGINT REFERENCES users(user_id),
    started_at TIMESTAMP DEFAULT NOW(),
    completed_at TIMESTAMP,
    status VARCHAR(20) DEFAULT 'IN_PROGRESS' -- IN_PROGRESS, COMPLETED, CANCELLED
);


-- Таблица 16: inventory_items

CREATE TABLE inventory_items (
    item_id BIGINT PRIMARY KEY,
    session_id BIGINT REFERENCES inventory_sessions(session_id),
    cell_id BIGINT REFERENCES warehouse_cells(cell_id),
    product_id BIGINT REFERENCES products(product_id),
    expected_quantity INT, -- Ожидаемое количество по системе
    actual_quantity INT,   -- Фактическое количество после пересчета
    discrepancy INT,       -- Разница
    counted_at TIMESTAMP DEFAULT NOW()
);


-- Таблица 17: order_statuses

CREATE TABLE order_statuses (
    status_id INT PRIMARY KEY,
    code VARCHAR(20) UNIQUE NOT NULL, -- NEW, PAID, PROCESSING, SHIPPED, DELIVERED, CANCELLED, RETURNED
    name VARCHAR(50) NOT NULL,
    is_final BOOLEAN DEFAULT FALSE
);


-- Таблица 18: payment_methods

CREATE TABLE payment_methods (
    method_id INT PRIMARY KEY,
    code VARCHAR(20) UNIQUE NOT NULL, -- ONLINE, COD, INSTALLMENT
    name VARCHAR(50) NOT NULL,
    requires_approval BOOLEAN DEFAULT FALSE
);


-- Таблица 19: orders

CREATE TABLE orders (
    order_id BIGINT PRIMARY KEY,
    user_id BIGINT REFERENCES users(user_id),
    payment_method_id INT REFERENCES payment_methods(method_id),
    status_id INT REFERENCES order_statuses(status_id),
    total_amount DECIMAL(12,2) NOT NULL DEFAULT 0,
    discount_amount DECIMAL(12,2) DEFAULT 0,
    final_amount DECIMAL(12,2) DEFAULT 0,
    delivery_address TEXT NOT NULL,
    comment TEXT,
    created_at TIMESTAMP DEFAULT NOW(),
    updated_at TIMESTAMP DEFAULT NOW(),
    delivery_date DATE,
    coupon_id BIGINT REFERENCES coupons(coupon_id) -- Если использован купон
);


-- Таблица 20: order_items

CREATE TABLE order_items (
    item_id BIGINT PRIMARY KEY,
    order_id BIGINT REFERENCES orders(order_id),
    offer_id BIGINT REFERENCES product_offers(offer_id), -- Привязка к предложению продавца
    product_id BIGINT REFERENCES products(product_id),
    seller_id BIGINT REFERENCES sellers(seller_id),
    quantity INT NOT NULL,
    price_snapshot DECIMAL(12,2) NOT NULL, -- Цена на момент заказа
    total_price DECIMAL(12,2) NOT NULL,
    status_id INT REFERENCES order_statuses(status_id),
    created_at TIMESTAMP DEFAULT NOW()
) PARTITION BY RANGE (created_at);


-- Таблица 21: order_status_log

CREATE TABLE order_status_log (
    log_id BIGINT PRIMARY KEY,
    order_id BIGINT REFERENCES orders(order_id),
    status_id INT REFERENCES order_statuses(status_id),
    changed_by BIGINT REFERENCES users(user_id),
    changed_at TIMESTAMP DEFAULT NOW(),
    comment TEXT
) PARTITION BY RANGE (changed_at);


-- Таблица 22: payments 

CREATE TABLE payments (
    payment_id BIGINT PRIMARY KEY,
    order_id BIGINT REFERENCES orders(order_id),
    amount DECIMAL(12,2) NOT NULL,
    payment_date TIMESTAMP DEFAULT NOW(),
    status VARCHAR(20) DEFAULT 'PENDING', -- PENDING, PAID, FAILED, REFUNDED
    transaction_id VARCHAR(100) UNIQUE,
    refund_date TIMESTAMP,
    refund_reason TEXT
);

-- Таблица 23: promotions (Акции)

CREATE TABLE promotions (
    promotion_id BIGINT PRIMARY KEY,
    name VARCHAR(200) NOT NULL,
    discount_percent INT CHECK (discount_percent BETWEEN 0 AND 100),
    start_date TIMESTAMP NOT NULL,
    end_date TIMESTAMP NOT NULL,
    is_active BOOLEAN DEFAULT TRUE,
    created_at TIMESTAMP DEFAULT NOW()
);


-- Таблица 24: promotion_products

CREATE TABLE promotion_products (
    promotion_id BIGINT REFERENCES promotions(promotion_id) ON DELETE CASCADE,
    product_id BIGINT REFERENCES products(product_id) ON DELETE CASCADE,
    PRIMARY KEY(promotion_id, product_id)
);


-- Таблица 25: coupons (Купоны)

CREATE TABLE coupons (
    coupon_id BIGINT PRIMARY KEY,
    code VARCHAR(50) UNIQUE NOT NULL,
    discount_amount DECIMAL(12,2) NOT NULL,
    valid_until TIMESTAMP NOT NULL,
    is_active BOOLEAN DEFAULT TRUE,
    max_uses INT DEFAULT 1,
    used_count INT DEFAULT 0
);


-- Таблица 26: user_coupons (Использование купонов)

CREATE TABLE user_coupons (
    user_coupon_id BIGINT PRIMARY KEY,
    user_id BIGINT REFERENCES users(user_id),
    coupon_id BIGINT REFERENCES coupons(coupon_id),
    used_at TIMESTAMP DEFAULT NOW(),
    order_id BIGINT REFERENCES orders(order_id) -- К какому заказу применен
);


-- Таблица 27: reviews 

CREATE TABLE reviews (
    review_id BIGINT PRIMARY KEY,
    user_id BIGINT REFERENCES users(user_id),
    product_id BIGINT REFERENCES products(product_id),
    order_id BIGINT REFERENCES orders(order_id), -- Только купившие могут оставить отзыв
    rating INT CHECK (rating BETWEEN 1 AND 5),
    comment TEXT,
    created_at TIMESTAMP DEFAULT NOW(),
    is_verified BOOLEAN DEFAULT FALSE -- Проверенная покупка
);

-- Таблица 28: shopping_cart (Временная корзина)

CREATE TABLE shopping_cart (
    cart_id BIGINT PRIMARY KEY,
    user_id BIGINT REFERENCES users(user_id),
    offer_id BIGINT REFERENCES product_offers(offer_id),
    product_id BIGINT REFERENCES products(product_id),
    quantity INT NOT NULL CHECK (quantity > 0),
    reserved_until TIMESTAMP DEFAULT NOW() + INTERVAL '30 minutes',
    session_id VARCHAR(100), -- Для гостей
    UNIQUE(user_id, offer_id, session_id)
);

-- Таблица 29: notifications

CREATE TABLE notifications (
    notification_id BIGINT PRIMARY KEY,
    user_id BIGINT REFERENCES users(user_id),
    type VARCHAR(50), -- ORDER_STATUS, PROMOTION, STOCK_ALERT
    message TEXT,
    is_read BOOLEAN DEFAULT FALSE,
    created_at TIMESTAMP DEFAULT NOW()
);

-- v_warehouse_balance (Остатки по товарам)

CREATE MATERIALIZED VIEW v_warehouse_balance AS
SELECT 
    p.product_id,
    p.name,
    p.sku,
    COALESCE(SUM(s.total_quantity), 0) AS total_stock,
    COALESCE(SUM(s.reserved_quantity), 0) AS total_reserved,
    COALESCE(SUM(s.total_quantity) - SUM(s.reserved_quantity), 0) AS available_stock,
    COUNT(DISTINCT s.cell_id) AS cells_used
FROM products p
LEFT JOIN stock s ON p.product_id = s.product_id
WHERE p.is_active = TRUE
GROUP BY p.product_id, p.name, p.sku;


-- v_seller_offers (Предложения продавцов)

CREATE MATERIALIZED VIEW v_seller_offers AS
SELECT 
    o.offer_id,
    o.seller_id,
    s.company_name,
    s.rating,
    o.product_id,
    p.name AS product_name,
    o.price,
    o.stock_quantity,
    o.delivery_days,
    o.is_active,
    COALESCE(AVG(r.rating), 0) AS product_avg_rating
FROM product_offers o
JOIN sellers s ON o.seller_id = s.seller_id
JOIN products p ON o.product_id = p.product_id
LEFT JOIN reviews r ON p.product_id = r.product_id
GROUP BY o.offer_id, s.company_name, s.rating, p.name, o.price, o.stock_quantity, o.delivery_days, o.is_active;


-- v_low_stock_alerts (Тревоги по остаткам)

CREATE MATERIALIZED VIEW v_low_stock_alerts AS
SELECT 
    product_id,
    name,
    sku,
    available_stock,
    CASE 
        WHEN available_stock < 5 THEN 'CRITICAL'
        WHEN available_stock < 20 THEN 'LOW'
        ELSE 'OK'
    END AS alert_level
FROM v_warehouse_balance
WHERE available_stock < 20
ORDER BY available_stock ASC;


-- Транзакция 1: Создание заказа с резервированием (Обработка конкурентных покупок)

CREATE OR REPLACE PROCEDURE sp_create_order(
    p_user_id BIGINT,
    p_payment_method_id INT,
    p_delivery_address TEXT,
    p_coupon_code VARCHAR(50),
    p_cart_items JSON -- [{"offer_id": 1, "quantity": 2}, ...]
)
LANGUAGE plpg
AS $$
DECLARE
    v_order_id BIGINT;
    v_item JSON;
    v_offer_id BIGINT;
    v_quantity INT;
    v_price DECIMAL(12,2);
    v_total DECIMAL(12,2) := 0;
    v_discount DECIMAL(12,2) := 0;
    v_coupon_id BIGINT;
    v_seller_id BIGINT;
    v_product_id BIGINT;
    v_stock_available INT;
BEGIN
    BEGIN 
        
        -- 1. Проверка купона
        IF p_coupon_code IS NOT NULL THEN
            SELECT coupon_id INTO v_coupon_id
            FROM coupons
            WHERE code = p_coupon_code 
              AND valid_until > NOW() 
              AND is_active = TRUE
              AND used_count < max_uses;
            
            IF v_coupon_id IS NULL THEN
                RAISE EXCEPTION 'Купон недействителен или истек';
            END IF;
        END IF;
        
        -- 2. Создание заказа
        INSERT INTO orders (
            user_id, 
            payment_method_id, 
            status_id, 
            total_amount, 
            discount_amount, 
            final_amount,
            delivery_address, 
            created_at,
            coupon_id
        )
        VALUES (
            p_user_id, 
            p_payment_method_id, 
            (SELECT status_id FROM order_statuses WHERE code = 'NEW'),
            0, 0, 0,
            p_delivery_address, 
            NOW(),
            v_coupon_id
        )
        RETURNING order_id INTO v_order_id;
        
        -- 3. Обработка каждой позиции корзины
        FOR v_item IN SELECT * FROM json_array_elements(p_cart_items)
        LOOP
            v_offer_id := (v_item->>'offer_id')::BIGINT;
            v_quantity := (v_item->>'quantity')::INT;
            
            -- Получаем данные предложения с блокировкой (FOR UPDATE)
            SELECT 
                o.price, 
                o.product_id, 
                o.seller_id,
                o.stock_quantity
            INTO 
                v_price, 
                v_product_id, 
                v_seller_id,
                v_stock_available
            FROM product_offers o
            WHERE o.offer_id = v_offer_id
            FOR UPDATE;
            
            -- Проверяем остаток у продавца
            IF v_stock_available < v_quantity THEN
                RAISE EXCEPTION 'Недостаточно товара у продавца (offer_id: %)', v_offer_id;
            END IF;
            
            -- Проверяем остаток на складе (с блокировкой)
            SELECT total_quantity - reserved_quantity INTO v_stock_available
            FROM stock
            WHERE product_id = v_product_id
            FOR UPDATE;
            
            IF v_stock_available < v_quantity THEN
                RAISE EXCEPTION 'Недостаточно товара на складе';
            END IF;
            
            -- Обновляем остаток у продавца
            UPDATE product_offers
            SET stock_quantity = stock_quantity - v_quantity,
                updated_at = NOW()
            WHERE offer_id = v_offer_id;
            
            -- Обновляем резерв на складе
            UPDATE stock
            SET reserved_quantity = reserved_quantity + v_quantity,
                last_updated = NOW()
            WHERE product_id = v_product_id;
            
            -- Создаем движение товара (RESERVE)
            INSERT INTO stock_movements (
                product_id, 
                cell_id, 
                movement_type, 
                quantity, 
                reference_id, 
                comment
            )
            SELECT 
                v_product_id,
                cell_id,
                'RESERVE',
                v_quantity,
                v_order_id,
                'Резерв по заказу #' || v_order_id
            FROM stock
            WHERE product_id = v_product_id
            AND reserved_quantity > 0;
            
            -- Вставляем позицию заказа
            INSERT INTO order_items (
                order_id, 
                offer_id, 
                product_id, 
                seller_id, 
                quantity, 
                price_snapshot, 
                total_price, 
                status_id,
                created_at
            )
            VALUES (
                v_order_id, 
                v_offer_id, 
                v_product_id, 
                v_seller_id, 
                v_quantity, 
                v_price, 
                v_price * v_quantity,
                (SELECT status_id FROM order_statuses WHERE code = 'NEW'),
                NOW()
            );
            
            -- Суммируем общую стоимость
            v_total := v_total + (v_price * v_quantity);
        END LOOP;
        
        -- 4. Применяем скидку по купону
        IF v_coupon_id IS NOT NULL THEN
            SELECT discount_amount INTO v_discount
            FROM coupons
            WHERE coupon_id = v_coupon_id;
            
            -- Обновляем использование купона
            UPDATE coupons
            SET used_count = used_count + 1
            WHERE coupon_id = v_coupon_id;
            
            -- Записываем использование
            INSERT INTO user_coupons (user_id, coupon_id, used_at, order_id)
            VALUES (p_user_id, v_coupon_id, NOW(), v_order_id);
        END IF;
        
        -- 5. Обновляем итоговую сумму заказа
        UPDATE orders
        SET 
            total_amount = v_total,
            discount_amount = COALESCE(v_discount, 0),
            final_amount = v_total - COALESCE(v_discount, 0),
            updated_at = NOW()
        WHERE order_id = v_order_id;
        
        -- 6. Очищаем корзину
        DELETE FROM shopping_cart 
        WHERE user_id = p_user_id;
        
        -- 7. Логируем статус
        INSERT INTO order_status_log (order_id, status_id, changed_by, changed_at, comment)
        VALUES (
            v_order_id, 
            (SELECT status_id FROM order_statuses WHERE code = 'NEW'),
            p_user_id, 
            NOW(), 
            'Заказ создан'
        );
        
        -- 8. Логируем аудит
        INSERT INTO audit_log (user_id, action_type, table_name, entity_id, new_data, action_time)
        VALUES (
            p_user_id, 
            'INSERT', 
            'orders', 
            v_order_id, 
            json_build_object('total_amount', v_total, 'final_amount', v_total - COALESCE(v_discount, 0)),
            NOW()
        );
        
        COMMIT;
        
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END;
END;
$$;


-- Транзакция 2: Обработка возврата (с обновлением всех систем)

CREATE OR REPLACE PROCEDURE sp_process_return(
    p_order_id BIGINT,
    p_item_id BIGINT,
    p_quantity INT,
    p_return_reason TEXT,
    p_is_defective BOOLEAN DEFAULT FALSE
)
LANGUAGE plpg
AS $$
DECLARE
    v_product_id BIGINT;
    v_seller_id BIGINT;
    v_offer_id BIGINT;
    v_refund_amount DECIMAL(12,2);
    v_payment_method_id INT;
    v_cell_code VARCHAR(20);
BEGIN
    BEGIN 
        
        -- 1. Получаем данные позиции заказа
        SELECT 
            product_id, 
            seller_id, 
            offer_id,
            total_price / quantity 
        INTO 
            v_product_id, 
            v_seller_id,
            v_offer_id,
            v_refund_amount
        FROM order_items
        WHERE item_id = p_item_id;
        
        -- 2. Получаем способ оплаты заказа
        SELECT payment_method_id INTO v_payment_method_id
        FROM orders
        WHERE order_id = p_order_id;
        
        -- 3. Определяем ячейку для возврата
        IF p_is_defective THEN
            v_cell_code := 'DEFECT';
        ELSE
            v_cell_code := 'RETURN';
        END IF;
        
        -- 4. Обновляем статус позиции заказа
        UPDATE order_items
        SET status_id = (SELECT status_id FROM order_statuses WHERE code = 'RETURNED')
        WHERE item_id = p_item_id;
        
        -- 5. Возвращаем товар продавцу (увеличиваем остаток)
        UPDATE product_offers
        SET stock_quantity = stock_quantity + p_quantity,
            updated_at = NOW()
        WHERE offer_id = v_offer_id;
        
        -- 6. Возвращаем товар на склад
        -- Находим ячейку возвратов/брака
        INSERT INTO stock (product_id, cell_id, total_quantity, reserved_quantity, last_updated)
        SELECT 
            v_product_id,
            (SELECT cell_id FROM warehouse_cells WHERE code = v_cell_code),
            p_quantity,
            0,
            NOW()
        ON CONFLICT (product_id, cell_id) 
        DO UPDATE SET 
            total_quantity = stock.total_quantity + p_quantity,
            last_updated = NOW();
        
        -- 7. Создаем движение RETURN
        INSERT INTO stock_movements (
            product_id, 
            cell_id, 
            movement_type, 
            quantity, 
            reference_id, 
            comment
        )
        SELECT 
            v_product_id,
            cell_id,
            'RETURN',
            p_quantity,
            p_order_id,
            'Возврат по заказу #' || p_order_id || ' (' || p_return_reason || ')'
        FROM warehouse_cells
        WHERE code = v_cell_code;
        
        -- 8. Создаем возвратный платеж
        INSERT INTO payments (
            order_id, 
            amount, 
            payment_date, 
            status, 
            refund_date, 
            refund_reason
        )
        VALUES (
            p_order_id, 
            v_refund_amount, 
            NOW(), 
            'REFUNDED', 
            NOW(),
            p_return_reason
        );
        
        -- 9. Обновляем статус заказа, если все позиции возвращены
        IF NOT EXISTS (
            SELECT 1 FROM order_items 
            WHERE order_id = p_order_id 
            AND status_id NOT IN (
                SELECT status_id FROM order_statuses WHERE code IN ('RETURNED', 'CANCELLED')
            )
        ) THEN
            UPDATE orders
            SET status_id = (SELECT status_id FROM order_statuses WHERE code = 'RETURNED'),
                updated_at = NOW()
            WHERE order_id = p_order_id;
        END IF;
        
        -- 10. Логируем статус
        INSERT INTO order_status_log (
            order_id, 
            status_id, 
            changed_by, 
            changed_at, 
            comment
        )
        SELECT 
            p_order_id,
            status_id,
            NULL,
            NOW(),
            'Возврат товара: ' || p_return_reason
        FROM order_statuses
        WHERE code = 'RETURNED';
        
        -- 11. Логируем аудит
        INSERT INTO audit_log (user_id, action_type, table_name, entity_id, new_data, action_time)
        VALUES (
            NULL, 
            'UPDATE', 
            'orders', 
            p_order_id, 
            json_build_object('status', 'RETURNED', 'refund_amount', v_refund_amount),
            NOW()
        );
        
        COMMIT;
        
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END;
END;
$$;


-- Транзакция 3: Инвентаризация (корректировка остатков)

CREATE OR REPLACE PROCEDURE sp_complete_inventory(
    p_session_id BIGINT,
    p_user_id BIGINT
)
LANGUAGE plpg
AS $$
DECLARE
    v_item RECORD;
BEGIN
    BEGIN 
        
        -- 1. Обновляем сессию
        UPDATE inventory_sessions
        SET completed_at = NOW(),
            status = 'COMPLETED'
        WHERE session_id = p_session_id;
        
        -- 2. Обрабатываем каждую позицию инвентаризации
        FOR v_item IN 
            SELECT 
                item_id,
                cell_id,
                product_id,
                expected_quantity,
                actual_quantity,
                (actual_quantity - expected_quantity) AS discrepancy
            FROM inventory_items
            WHERE session_id = p_session_id
              AND actual_quantity IS NOT NULL
              AND actual_quantity != expected_quantity
        LOOP
            -- 3. Корректируем остатки в stock
            UPDATE stock
            SET total_quantity = v_item.actual_quantity,
                last_updated = NOW()
            WHERE cell_id = v_item.cell_id
              AND product_id = v_item.product_id;
            
            -- 4. Создаем движение INVENTORY
            INSERT INTO stock_movements (
                product_id,
                cell_id,
                movement_type,
                quantity,
                old_quantity,
                new_quantity,
                reference_id,
                comment
            )
            VALUES (
                v_item.product_id,
                v_item.cell_id,
                'INVENTORY',
                ABS(v_item.discrepancy),
                v_item.expected_quantity,
                v_item.actual_quantity,
                p_session_id,
                'Корректировка при инвентаризации'
            );
            
            -- 5. Логируем аудит
            INSERT INTO audit_log (
                user_id, 
                action_type, 
                table_name, 
                entity_id, 
                old_data, 
                new_data, 
                action_time
            )
            VALUES (
                p_user_id,
                'UPDATE',
                'stock',
                v_item.product_id,
                json_build_object('quantity', v_item.expected_quantity),
                json_build_object('quantity', v_item.actual_quantity),
                NOW()
            );
        END LOOP;
        
        COMMIT;
        
    EXCEPTION
        WHEN OTHERS THEN
            ROLLBACK;
            RAISE;
    END;
END;
$$;



конец


5. КОНКУРЕНТНЫЕ ТРАНЗАКЦИИ (ВАЖНЫЙ РАЗДЕЛ)
Проблемы, которые возникают при параллельных операциях:
1. Потерянное обновление (Lost Update)
Сценарий: Два менеджера одновременно обновляют остаток товара.

Менеджер А читает остаток: 10 шт.

Менеджер Б читает остаток: 10 шт.

Менеджер А списывает 2 шт.: 10 - 2 = 8 шт.

Менеджер Б списывает 3 шт.: 10 - 3 = 7 шт. (НЕПРАВИЛЬНО! Должно быть 8 - 3 = 5)
Решение: Использовать SELECT ... FOR UPDATE для блокировки строки.

2. "Грязное" чтение (Dirty Read)
Сценарий: Один клиент оформляет заказ, второй смотрит остатки.

Клиент А начинает транзакцию, резервирует 5 шт. (еще не закоммитил).

Клиент Б видит остаток 5 шт. (хотя они уже зарезервированы) и тоже резервирует.

Клиент А откатывает транзакцию.

Клиент Б остался с резервом, которого физически нет.
Решение: Использовать уровень изоляции READ COMMITTED.

3. Неповторяемое чтение (Non-repeatable Read)
Сценарий: Менеджер формирует отчет по остаткам.

Менеджер читает остаток товара: 100 шт.

В это время другой менеджер принимает поставку 50 шт.

Менеджер снова читает остаток: 150 шт.

Отчет неконсистентен.
Решение: Использовать уровень изоляции REPEATABLE READ.

4. Фантомные строки (Phantom Read)
Сценарий: Менеджер смотрит список товаров с нулевым остатком.

Менеджер выполняет SELECT * FROM stock WHERE total_quantity = 0.

В это время другой менеджер создает новую запись для товара с нулевым остатком.

Менеджер снова выполняет запрос — видит новую строку (фантом).
Решение: Использовать уровень изоляции SERIALIZABLE.

Пример защиты от потери обновления:

-- Сессия 1
BEGIN;
SELECT total_quantity FROM stock WHERE product_id = 1 FOR UPDATE;
-- total_quantity = 10
UPDATE stock SET total_quantity = 8 WHERE product_id = 1;
COMMIT;

-- Сессия 2 (если запустить параллельно, будет ждать завершения Сессии 1)
BEGIN;
SELECT total_quantity FROM stock WHERE product_id = 1 FOR UPDATE;
-- total_quantity = 8 (уже обновленное значение)
UPDATE stock SET total_quantity = 5 WHERE product_id = 1;
COMMIT;
6. ТРИГГЕРЫ ДЛЯ АВТОМАТИЗАЦИИ
Триггер 1: Автоматическое обновление рейтинга продавца

CREATE OR REPLACE FUNCTION fn_update_seller_rating()
RETURNS TRIGGER AS $$
DECLARE
    v_seller_id BIGINT;
BEGIN
    -- Получаем продавца по товару в отзыве
    SELECT seller_id INTO v_seller_id
    FROM product_offers
    WHERE product_id = NEW.product_id
    LIMIT 1;
    
    -- Обновляем средний рейтинг
    UPDATE sellers
    SET rating = (
        SELECT AVG(r.rating)
        FROM reviews r
        JOIN product_offers o ON r.product_id = o.product_id
        WHERE o.seller_id = v_seller_id
    )
    WHERE seller_id = v_seller_id;
    
    RETURN NEW;
END;
$$ LANGUAGE plpg;

CREATE TRIGGER trg_update_seller_rating
AFTER INSERT OR UPDATE ON reviews
FOR EACH ROW
EXECUTE FUNCTION fn_update_seller_rating();
Триггер 2: Автоматическое логирование аудита для всех таблиц

CREATE OR REPLACE FUNCTION fn_audit_log()
RETURNS TRIGGER AS $$
DECLARE
    v_old_data JSON;
    v_new_data JSON;
BEGIN
    IF TG_OP = 'DELETE' THEN
        v_old_data = row_to_json(OLD);
        v_new_data = NULL;
    ELSIF TG_OP = 'UPDATE' THEN
        v_old_data = row_to_json(OLD);
        v_new_data = row_to_json(NEW);
    ELSE -- INSERT
        v_old_data = NULL;
        v_new_data = row_to_json(NEW);
    END IF;
    
    INSERT INTO audit_log (
        user_id, 
        action_type, 
        table_name, 
        entity_id, 
        old_data, 
        new_data, 
        action_time
    )
    VALUES (
        current_setting('app.current_user_id', TRUE)::BIGINT,
        TG_OP,
        TG_TABLE_NAME,
        COALESCE(NEW.entity_id, OLD.entity_id),
        v_old_data,
        v_new_data,
        NOW()
    );
    
    RETURN NULL;
END;
$$ LANGUAGE plpg;

-- Пример применения к таблице orders
CREATE TRIGGER trg_audit_orders
AFTER INSERT OR UPDATE OR DELETE ON orders
FOR EACH ROW
EXECUTE FUNCTION fn_audit_log();
7. СЛОЖНЫЕ -ЗАПРОСЫ (Для DML-секции)
Запрос 1: Топ-5 продавцов по выручке за месяц

SELECT 
    s.seller_id,
    s.company_name,
    s.rating,
    COUNT(DISTINCT o.order_id) AS orders_count,
    SUM(oi.total_price) AS total_revenue,
    RANK() OVER (ORDER BY SUM(oi.total_price) DESC) AS revenue_rank
FROM sellers s
JOIN order_items oi ON s.seller_id = oi.seller_id
JOIN orders o ON oi.order_id = o.order_id
WHERE o.created_at >= DATE_TRUNC('month', NOW())
  AND o.status_id NOT IN (
      SELECT status_id FROM order_statuses WHERE code IN ('CANCELLED', 'RETURNED')
  )
GROUP BY s.seller_id, s.company_name, s.rating
ORDER BY total_revenue DESC
LIMIT 5;
Запрос 2: Анализ эффективности склада (заполненность зон)

SELECT 
    z.name AS zone_name,
    COUNT(DISTINCT c.cell_id) AS total_cells,
    COUNT(DISTINCT s.stock_id) AS occupied_cells,
    ROUND(COUNT(DISTINCT s.stock_id)::DECIMAL / COUNT(DISTINCT c.cell_id) * 100, 2) AS utilization_percent,
    COALESCE(SUM(s.total_quantity), 0) AS total_items,
    COALESCE(SUM(s.reserved_quantity), 0) AS reserved_items
FROM warehouse_zones z
JOIN warehouse_cells c ON z.zone_id = c.zone_id
LEFT JOIN stock s ON c.cell_id = s.cell_id
GROUP BY z.name
ORDER BY utilization_percent DESC;
Запрос 3: Время жизни заказа по статусам (оконные функции)

SELECT 
    order_id,
    status_code,
    changed_at,
    LAG(changed_at) OVER (PARTITION BY order_id ORDER BY changed_at) AS prev_change,
    EXTRACT(EPOCH FROM (changed_at - LAG(changed_at) OVER (PARTITION BY order_id ORDER BY changed_at))) / 3600 AS hours_in_status
FROM order_status_log l
JOIN order_statuses s ON l.status_id = s.status_id
WHERE order_id = 123
ORDER BY changed_at;
Запрос 4: Предложения по автозакупке (с учетом популярности)

SELECT 
    p.product_id,
    p.name,
    p.sku,
    wb.available_stock,
    p.reorder_level,
    (p.reorder_level - wb.available_stock) AS order_recommendation,
    AVG(oi.quantity) AS avg_sales_per_day,
    (SELECT MIN(price) FROM product_prices WHERE product_id = p.product_id AND is_current = TRUE) AS current_price
FROM products p
JOIN v_warehouse_balance wb ON p.product_id = wb.product_id
LEFT JOIN order_items oi ON p.product_id = oi.product_id
LEFT JOIN orders o ON oi.order_id = o.order_id
WHERE wb.available_stock < p.reorder_level
  AND o.created_at >= NOW() - INTERVAL '30 days'
GROUP BY p.product_id, p.name, p.sku, wb.available_stock, p.reorder_level
ORDER BY avg_sales_per_day DESC;
Запрос 5: История движений по товару (полный аудит)

SELECT 
    sm.movement_id,
    sm.movement_type,
    sm.quantity,
    sm.old_quantity,
    sm.new_quantity,
    sm.movement_time,
    c.code AS cell_code,
    CASE 
        WHEN sm.movement_type = 'SUPPLY' THEN 'Поставка #' || sm.reference_id::TEXT
        WHEN sm.movement_type = 'SHIPMENT' THEN 'Отгрузка заказа #' || sm.reference_id::TEXT
        WHEN sm.movement_type = 'RETURN' THEN 'Возврат заказа #' || sm.reference_id::TEXT
        ELSE 'Инвентаризация #' || sm.reference_id::TEXT
    END AS reference
FROM stock_movements sm
LEFT JOIN warehouse_cells c ON sm.cell_id = c.cell_id
WHERE sm.product_id = 123
ORDER BY sm.movement_time DESC;
8. ИНДЕКСЫ ДЛЯ ПРОИЗВОДИТЕЛЬНОСТИ

-- Основные индексы
CREATE INDEX idx_orders_user_id ON orders(user_id);
CREATE INDEX idx_orders_status_created ON orders(status_id, created_at);
CREATE INDEX idx_order_items_order_id ON order_items(order_id);
CREATE INDEX idx_order_items_product_id ON order_items(product_id);
CREATE INDEX idx_order_items_seller_id ON order_items(seller_id);
CREATE INDEX idx_stock_product_cell ON stock(product_id, cell_id);
CREATE INDEX idx_stock_quantity ON stock(total_quantity, reserved_quantity);
CREATE INDEX idx_product_prices_current ON product_prices(product_id) WHERE is_current = TRUE;
CREATE INDEX idx_product_offers_seller ON product_offers(seller_id, is_active);
CREATE INDEX idx_product_offers_price ON product_offers(price);
CREATE INDEX idx_order_status_log_order_time ON order_status_log(order_id, changed_at);
CREATE INDEX idx_shopping_cart_user_reserved ON shopping_cart(user_id, reserved_until);
CREATE INDEX idx_stock_movements_product_time ON stock_movements(product_id, movement_time);
CREATE INDEX idx_stock_movements_type ON stock_movements(movement_type);
CREATE INDEX idx_reviews_product_rating ON reviews(product_id, rating);
CREATE INDEX idx_inventory_session_status ON inventory_sessions(status);

-- Полнотекстовый поиск
CREATE INDEX idx_products_name_gin ON products USING gin(to_tsvector('russian', name));
CREATE INDEX idx_products_sku_gin ON products USING gin(to_tsvector('russian', sku));

-- Составной индекс для отчетности
CREATE INDEX idx_orders_created_status_total ON orders(created_at, status_id, total_amount);
9. ПАРТИЦИОНИРОВАНИЕ (Полное описание)

-- order_items по месяцам
CREATE TABLE order_items_2026_01 PARTITION OF order_items
    FOR VALUES FROM ('2026-01-01') TO ('2026-02-01');

CREATE TABLE order_items_2026_02 PARTITION OF order_items
    FOR VALUES FROM ('2026-02-01') TO ('2026-03-01');

-- order_status_log по месяцам
CREATE TABLE order_status_log_2026_01 PARTITION OF order_status_log
    FOR VALUES FROM ('2026-01-01') TO ('2026-02-01');

-- stock_movements по кварталам (для аналитики)
CREATE TABLE stock_movements_2026_q1 PARTITION OF stock_movements
    FOR VALUES FROM ('2026-01-01') TO ('2026-04-01');

-- audit_log по месяцам
CREATE TABLE audit_log_2026_01 PARTITION OF audit_log
    FOR VALUES FROM ('2026-01-01') TO ('2026-02-01');

объясни в общем, что тут и как работает. все ли точно работает согласно идеи. мне также нужно Написать -запросы, которые показывают, как система работает.