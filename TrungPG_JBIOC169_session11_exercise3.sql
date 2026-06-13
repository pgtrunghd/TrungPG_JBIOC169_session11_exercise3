CREATE TABLE products (
    product_id SERIAL PRIMARY KEY,
    product_name VARCHAR(100),
    stock INT,
    price NUMERIC(10,2)
);

CREATE TABLE orders (
    order_id SERIAL PRIMARY KEY,
    customer_name VARCHAR(100),
    total_amount NUMERIC(10,2),
    created_at TIMESTAMP DEFAULT NOW()
);

CREATE TABLE order_items (
    order_item_id SERIAL PRIMARY KEY,
    order_id INT REFERENCES orders(order_id),
    product_id INT REFERENCES products(product_id),
    quantity INT,
    subtotal NUMERIC(10,2)
);

INSERT INTO products (product_name, stock, price) VALUES
('Sản phẩm 1', 5, 100.00), -- ID = 1, Đủ hàng cho Nguyen Van A
('Sản phẩm 2', 2, 200.00); -- ID = 2, Đủ hàng cho Nguyen Van A

CREATE OR REPLACE PROCEDURE place_order(
    p_customer_name VARCHAR,
    p_product_ids INT[],   -- Mảng chứa danh sách ID sản phẩm (Ví dụ: ARRAY[1, 2])
    p_quantities INT[]     -- Mảng chứa số lượng tương ứng (Ví dụ: ARRAY[2, 1])
)
LANGUAGE plpgsql
AS $$
DECLARE
    v_order_id INT;
    v_total_amount NUMERIC(10,2) := 0;
    i INT;
    v_stock INT;
    v_price NUMERIC(10,2);
    v_subtotal NUMERIC(10,2);
BEGIN
    IF array_length(p_product_ids, 1) <> array_length(p_quantities, 1) THEN
        RAISE NOTICE 'Lỗi: Danh sách sản phẩm và số lượng không khớp nhau!';
        RETURN;
    END IF;

    INSERT INTO orders (customer_name, total_amount) 
    VALUES (p_customer_name, 0)
    RETURNING order_id INTO v_order_id;

    FOR i IN 1..array_length(p_product_ids, 1) LOOP
        
        SELECT stock, price INTO v_stock, v_price 
        FROM products 
        WHERE product_id = p_product_ids[i];

        IF v_stock < p_quantities[i] THEN
            RAISE NOTICE 'Thất bại: Sản phẩm ID % không đủ hàng trong kho (Hiện còn %). Tiến hành ROLLBACK...', 
                         p_product_ids[i], v_stock;
            
            ROLLBACK; 
            RETURN;   
        END IF;

        UPDATE products 
        SET stock = stock - p_quantities[i] 
        WHERE product_id = p_product_ids[i];

        v_subtotal := v_price * p_quantities[i];
        v_total_amount := v_total_amount + v_subtotal;

        INSERT INTO order_items (order_id, product_id, quantity, subtotal)
        VALUES (v_order_id, p_product_ids[i], p_quantities[i], v_subtotal);

    END LOOP;

    UPDATE orders 
    SET total_amount = v_total_amount 
    WHERE order_id = v_order_id;

    RAISE NOTICE 'Đặt hàng thành công cho khách hàng %! Tổng tiền: %. Tiến hành COMMIT...', 
                 p_customer_name, v_total_amount;
                 
    COMMIT; -- Gọi COMMIT tường minh để hoàn tất

END;
$$;

CALL place_order(
    'Nguyen Van A', 
    ARRAY[1, 2], -- Mảng ID sản phẩm
    ARRAY[2, 1]  -- Mảng số lượng tương ứng
);

CALL place_order(
    'Nguyen Van A', 
    ARRAY[1, 2], -- Mảng ID sản phẩm
    ARRAY[5, 1]  -- Mảng số lượng tương ứng
);

-- =========================================================
-- YÊU CẦU 2: MÔ PHỎNG LỖI VÀ ĐỐI CHIẾU TRANSACTION
-- =========================================================

-- Khởi tạo lỗi
UPDATE products SET stock = 0 WHERE product_id = 2;

-- [2a] Chạy CÓ TRANSACTION (Dữ liệu an toàn)
CALL place_order('Nguyen Van A', ARRAY[1, 2], ARRAY[2, 1]);
SELECT * FROM products; -- Nhìn kết quả: Kho không đổi

-- [2b] Chạy KHÔNG CÓ TRANSACTION (Dữ liệu bị lỗi)
UPDATE products SET stock = stock - 2 WHERE product_id = 1;
-- Lệnh dưới lỗi nhưng lệnh trên đã làm hao hụt kho sản phẩm 1:
UPDATE products SET stock = stock - 1 WHERE product_id = 2; 
SELECT * FROM products;